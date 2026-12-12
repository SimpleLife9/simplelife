-- SL11 DEV: independent reads with optional criterion; preserve all owner and receipt checks.
ALTER TABLE public.external_metric_link ALTER COLUMN success_criterion_id DROP NOT NULL;
CREATE OR REPLACE FUNCTION private.sl11_guard_link() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $$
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

CREATE OR REPLACE FUNCTION public.sl11_issue_metric_challenge(p_auth_user_id uuid,p_link_id uuid,p_from date,p_to date) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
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

CREATE OR REPLACE FUNCTION public.sl11_redeem_verified_metric(p_auth_user_id uuid,p_link_id uuid,p_receipt jsonb,p_digest text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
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
