// ignorar errores, en este proyecto no usamos Deno lint ni Deno fmt
// supabase/functions/admin-create-staff/index.ts
// Solo un admin autenticado puede invocarla. Invita por correo a un mentor/admin.
import { createClient } from 'npm:@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*', // en producción, pon el dominio de tu frontend
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Método no permitido' }, 405);

  const url = Deno.env.get('SUPABASE_URL')!;
  const authHeader = req.headers.get('Authorization') ?? '';

  // 1. ¿Quién llama? (se valida con el JWT, no con datos del body)
  const caller = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: { user } } = await caller.auth.getUser();
  if (!user) return json({ error: 'No autenticado' }, 401);

  // 2. Cliente con service_role (solo existe en el servidor)
  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

  // 3. ¿El que llama es admin?
  const { data: profile } = await admin
    .from('users')
    .select('roles(name)')
    .eq('auth_id', user.id)
    .single();
  // deno-lint-ignore no-explicit-any
  if ((profile as any)?.roles?.name !== 'admin') return json({ error: 'Prohibido' }, 403);

  // 4. Validar entrada
  let payload: { email?: string; name?: string; last_names?: string; role?: string };
  try { payload = await req.json(); } catch { return json({ error: 'JSON inválido' }, 400); }

  const email = payload.email?.trim().toLowerCase();
  const name = payload.name?.trim();
  const last_names = payload.last_names?.trim() ?? '';
  const role = payload.role;

  if (!email || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json({ error: 'Correo inválido' }, 400);
  if (!name) return json({ error: 'El nombre es obligatorio' }, 400);
  if (!role || !['mentor', 'admin'].includes(role)) return json({ error: 'Rol inválido' }, 400);

  // 5. Invitar (el usuario define su propia contraseña)
  const { data: invited, error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, {
    data: { name, last_names },
    redirectTo: Deno.env.get('SITE_URL') ?? undefined, // opcional: secret SITE_URL
  });
  if (inviteError || !invited?.user) return json({ error: inviteError?.message ?? 'No se pudo invitar' }, 400);

  // 6. El trigger lo creó como consultant: se eleva el rol
  const { data: roleRow } = await admin.from('roles').select('id').eq('name', role).single();
  const { error: updateError } = await admin
    .from('users')
    .update({ role_id: roleRow!.id })
    .eq('auth_id', invited.user.id);

  if (updateError) {
    // rollback: no dejar una cuenta invitada con el rol equivocado
    await admin.auth.admin.deleteUser(invited.user.id);
    return json({ error: 'No se pudo asignar el rol' }, 500);
  }

  return json({ ok: true });
});