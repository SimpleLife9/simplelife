import { createHandler } from './handler.mjs';
Deno.serve(createHandler({projectUrl:Deno.env.get('SUPABASE_URL'),serviceKey:Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}));

