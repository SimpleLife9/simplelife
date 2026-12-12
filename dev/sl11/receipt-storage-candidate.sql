-- Candidate only; use transaction rollback in SimpleLife DEV. No source changes.
CREATE TABLE public.external_metric_link(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 success_criterion_id uuid,
 source text NOT NULL,
 metric text NOT NULL,
 source_scope jsonb NOT NULL,
 unit text NOT NULL CHECK(unit IN('CUP','USD','EUR')),
 status text NOT NULL DEFAULT 'active' CHECK(status IN('active','revoked')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 revoked_at timestamptz,
 UNIQUE(id,owner_user_id),
 FOREIGN KEY(success_criterion_id,owner_user_id) REFERENCES public.success_criterion(id,owner_user_id) ON DELETE RESTRICT,
 CHECK((status='active' AND revoked_at IS NULL) OR (status='revoked' AND revoked_at IS NOT NULL)),
 CHECK(jsonb_typeof(source_scope)='object' AND (
 (source='battlecruiser' AND metric IN('inventory_value','closed_sales_total') AND source_scope ? 'warehouseId' AND source_scope-'warehouseId'='{}'::jsonb AND source_scope->>'warehouseId' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
 OR (source='battlecruiser' AND metric='closed_jornada_sales' AND source_scope ?& ARRAY['warehouseId','jornadaId'] AND source_scope-ARRAY['warehouseId','jornadaId']='{}'::jsonb AND source_scope->>'warehouseId' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' AND source_scope->>'jornadaId' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
 OR (source='cuevacoin' AND metric='payable_contact_total' AND source_scope ? 'contactId' AND source_scope-'contactId'='{}'::jsonb AND source_scope->>'contactId' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
 ) IS TRUE)
);
CREATE INDEX external_metric_link_owner_idx ON public.external_metric_link(owner_user_id);
CREATE INDEX external_metric_link_criterion_idx ON public.external_metric_link(success_criterion_id,owner_user_id);
ALTER TABLE public.external_metric_link ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.external_metric_link FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.external_metric_link TO authenticated;
GRANT INSERT(id,owner_user_id,success_criterion_id,source,metric,source_scope,unit),UPDATE(status) ON public.external_metric_link TO authenticated;
CREATE POLICY external_metric_link_read ON public.external_metric_link FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY external_metric_link_insert ON public.external_metric_link FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY external_metric_link_revoke ON public.external_metric_link FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE FUNCTION private.sl11_guard_link() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.success_criterion_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.success_criterion c WHERE c.id=NEW.success_criterion_id AND c.owner_user_id=NEW.owner_user_id AND c.status='active' AND c.comparison IN('gte','lte') AND c.unit=NEW.unit AND (c.valid_until IS NULL OR c.valid_until>=CURRENT_DATE)) THEN
   RAISE EXCEPTION 'criterion_unavailable' USING ERRCODE='42501';
  END IF;
 ELSE
  IF OLD.status<>'active' OR NEW.status<>'revoked' THEN RAISE EXCEPTION 'invalid_revocation' USING ERRCODE='42501'; END IF;
  NEW.revoked_at=clock_timestamp();
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.sl11_guard_link() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER sl11_link_guard BEFORE INSERT OR UPDATE ON public.external_metric_link FOR EACH ROW EXECUTE FUNCTION private.sl11_guard_link();
CREATE TRIGGER sl11_link_audit AFTER INSERT OR UPDATE ON public.external_metric_link FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();

CREATE TABLE private.external_metric_challenge(
 nonce text PRIMARY KEY CHECK(nonce ~ '^[0-9a-f]{64}$'),
 binding text NOT NULL UNIQUE CHECK(binding ~ '^[0-9a-f]{64}$'),
 owner_user_id uuid NOT NULL,
 link_id uuid NOT NULL,
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start AND period_end-period_start<=366),
 issued_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK(expires_at>issued_at AND expires_at<=issued_at+interval '5 minutes'),
 consumed_at timestamptz,
 FOREIGN KEY(link_id,owner_user_id) REFERENCES public.external_metric_link(id,owner_user_id) ON DELETE RESTRICT
);
CREATE INDEX external_metric_challenge_link_idx ON private.external_metric_challenge(link_id,owner_user_id);
ALTER TABLE private.external_metric_challenge ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.external_metric_challenge FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE public.external_metric_receipt(
 id uuid PRIMARY KEY,
 owner_user_id uuid NOT NULL,
 link_id uuid NOT NULL,
 source_receipt_id uuid NOT NULL UNIQUE,
 nonce text NOT NULL UNIQUE REFERENCES private.external_metric_challenge(nonce) ON DELETE RESTRICT,
 receipt_sha256 text NOT NULL UNIQUE CHECK(receipt_sha256 ~ '^[0-9a-f]{64}$'),
 key_id text NOT NULL CHECK(key_id ~ '^[a-z0-9_-]{1,64}$'),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 observed_at timestamptz NOT NULL,
 received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 value_minor bigint NOT NULL CHECK(value_minor BETWEEN 0 AND 100000000000000),
 unit text NOT NULL CHECK(unit IN('CUP','USD','EUR')),
 quality text NOT NULL CHECK(quality IN('source_reported','source_reported_estimate')),
 FOREIGN KEY(link_id,owner_user_id) REFERENCES public.external_metric_link(id,owner_user_id) ON DELETE RESTRICT,
 CHECK(observed_at<=received_at)
);
CREATE INDEX external_metric_receipt_link_idx ON public.external_metric_receipt(link_id,owner_user_id);
CREATE INDEX external_metric_receipt_owner_idx ON public.external_metric_receipt(owner_user_id);
ALTER TABLE public.external_metric_receipt ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.external_metric_receipt FROM PUBLIC,anon,authenticated,service_role;
-- Do not expose nonce/binding or receipt digest to clients.
GRANT SELECT(id,owner_user_id,link_id,period_start,period_end,observed_at,received_at,value_minor,unit,quality) ON public.external_metric_receipt TO authenticated;
CREATE POLICY external_metric_receipt_read ON public.external_metric_receipt FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));

-- Only the trusted destination server may invoke these RPCs, after verifying
-- the signed-in user and (for redemption) the source signature against a
-- server-pinned key. The database transaction re-checks identity, link,
-- criterion and one-use capability. No application client has EXECUTE.
CREATE FUNCTION public.sl11_issue_metric_challenge(p_auth_user_id uuid,p_link_id uuid,p_from date,p_to date) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE l public.external_metric_link%ROWTYPE; n text; b text; t timestamptz;
BEGIN
 SELECT x.* INTO l FROM public.external_metric_link x JOIN public.user_profile u ON u.id=x.owner_user_id
 WHERE x.id=p_link_id AND u.auth_user_id=p_auth_user_id AND u.account_status='active' AND x.status='active' FOR UPDATE OF x,u;
 IF FOUND AND l.success_criterion_id IS NOT NULL THEN
  PERFORM 1 FROM public.success_criterion c WHERE c.id=l.success_criterion_id AND c.owner_user_id=l.owner_user_id AND c.status='active' AND c.unit=l.unit AND (c.valid_until IS NULL OR c.valid_until>=CURRENT_DATE) FOR UPDATE;
 END IF;
 IF NOT FOUND OR p_from IS NULL OR p_to IS NULL OR p_to<p_from OR p_to-p_from>366 OR p_to>CURRENT_DATE THEN RAISE EXCEPTION 'link_unavailable' USING ERRCODE='42501';END IF;
 t=date_trunc('milliseconds',clock_timestamp());n=encode(extensions.gen_random_bytes(32),'hex');b=encode(extensions.gen_random_bytes(32),'hex');
 INSERT INTO private.external_metric_challenge(nonce,binding,owner_user_id,link_id,period_start,period_end,issued_at,expires_at) VALUES(n,b,l.owner_user_id,l.id,p_from,p_to,t,t+interval '5 minutes');
 RETURN jsonb_build_object('v',1,'audience','simplelife-dev','nonce',n,'binding',b,'source',l.source,'metric',l.metric,'scope',l.source_scope,'unit',l.unit,'period',jsonb_build_object('from',p_from,'to',p_to),'issuedAt',to_char(t AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),'expiresAt',to_char((t+interval '5 minutes') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'));
END $$;
REVOKE ALL ON FUNCTION public.sl11_issue_metric_challenge(uuid,uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl11_issue_metric_challenge(uuid,uuid,date,date) TO service_role;
CREATE FUNCTION public.sl11_redeem_verified_metric(p_auth_user_id uuid,p_link_id uuid,p_receipt jsonb,p_digest text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE l public.external_metric_link%ROWTYPE;c private.external_metric_challenge%ROWTYPE; rid uuid; obs timestamptz; t timestamptz;
BEGIN
 SELECT x.* INTO l FROM public.external_metric_link x JOIN public.user_profile u ON u.id=x.owner_user_id
 WHERE x.id=p_link_id AND u.auth_user_id=p_auth_user_id AND u.account_status='active' AND x.status='active' FOR UPDATE OF x,u;
 IF FOUND AND l.success_criterion_id IS NOT NULL THEN
  PERFORM 1 FROM public.success_criterion k WHERE k.id=l.success_criterion_id AND k.owner_user_id=l.owner_user_id AND k.status='active' AND k.unit=l.unit AND (k.valid_until IS NULL OR k.valid_until>=CURRENT_DATE) FOR UPDATE;
 END IF;
 IF NOT FOUND THEN RAISE EXCEPTION 'link_unavailable' USING ERRCODE='42501';END IF;
 SELECT * INTO c FROM private.external_metric_challenge WHERE nonce=p_receipt->>'nonce' AND binding=p_receipt->>'binding' AND link_id=l.id AND owner_user_id=l.owner_user_id FOR UPDATE;
 t=clock_timestamp();
 IF NOT FOUND OR c.consumed_at IS NOT NULL OR c.expires_at<=t THEN RAISE EXCEPTION 'challenge_unavailable' USING ERRCODE='42501';END IF;
 IF (p_receipt->>'v'='1' AND p_receipt->>'audience'='simplelife-dev' AND p_receipt->>'source'=l.source AND p_receipt->>'metric'=l.metric AND p_receipt->'scope'=l.source_scope AND p_receipt->>'unit'=l.unit AND p_receipt->>'minorUnitScale'='2' AND p_receipt->'period'=jsonb_build_object('from',c.period_start,'to',c.period_end) AND (p_receipt->>'expiresAt')::timestamptz=c.expires_at AND p_receipt->>'quality'=CASE WHEN l.metric IN('closed_sales_total','closed_jornada_sales') THEN 'source_reported_estimate' ELSE 'source_reported' END AND p_receipt->>'valueMinor' ~ '^(0|[1-9][0-9]{0,14})$') IS NOT TRUE THEN RAISE EXCEPTION 'receipt_mismatch' USING ERRCODE='42501';END IF;
 obs=(p_receipt->>'observedAt')::timestamptz;
 IF obs IS NULL OR obs<c.issued_at OR obs>t OR (p_receipt->>'issuedAt')::timestamptz<obs OR (p_receipt->>'issuedAt')::timestamptz>t THEN RAISE EXCEPTION 'receipt_time_mismatch' USING ERRCODE='42501';END IF;
 rid=private.uuidv7();
 INSERT INTO public.external_metric_receipt(id,owner_user_id,link_id,source_receipt_id,nonce,receipt_sha256,key_id,period_start,period_end,observed_at,received_at,value_minor,unit,quality)
 VALUES(rid,l.owner_user_id,l.id,(p_receipt->>'receiptId')::uuid,c.nonce,p_digest,p_receipt->>'keyId',c.period_start,c.period_end,obs,t,(p_receipt->>'valueMinor')::bigint,l.unit,p_receipt->>'quality');
 UPDATE private.external_metric_challenge SET consumed_at=t WHERE nonce=c.nonce;
 INSERT INTO public.audit_event(id,account_user_id,actor_user_id,action,entity_type,entity_id,result,source,details,occurred_at,recorded_at)
 VALUES(private.uuidv7(),l.owner_user_id,l.owner_user_id,'external_metric_receipt.created','external_metric_receipt',rid,'success','user',jsonb_build_object('source',l.source,'metric',l.metric,'quality',p_receipt->>'quality'),t,t);
 RETURN rid;
END $$;
REVOKE ALL ON FUNCTION public.sl11_redeem_verified_metric(uuid,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl11_redeem_verified_metric(uuid,uuid,jsonb,text) TO service_role;
