import { createHandler } from './handler.mjs';
Deno.serve(createHandler({projectUrl:Deno.env.get('SUPABASE_URL')}));
