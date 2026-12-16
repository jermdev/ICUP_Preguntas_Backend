-- ============================================================================
-- 007: PERFIL DEL USUARIO LOGUEADO (reemplaza al antiguo auth_login)
-- La tabla roles quedó cerrada a la API en la migración 004, por eso el
-- frontend no puede hacer .select('*, roles(name)'). Este RPC lo resuelve.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_my_profile()
RETURNS TABLE (
  user_id BIGINT,
  name VARCHAR,
  last_names VARCHAR,
  email VARCHAR,
  role_name VARCHAR,
  family_group_id INT,
  family_group_name VARCHAR
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT
    u.id,
    u.name,
    u.last_names,
    u.email,
    r.name,
    u.family_group_id,
    fg.name
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  LEFT JOIN public.family_groups fg ON fg.id = u.family_group_id
  WHERE u.auth_id = auth.uid()
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perfil no encontrado';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_my_profile() FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_my_profile() TO authenticated;

-- Refrescar la caché de esquema de la API (por si no ves las funciones nuevas)
NOTIFY pgrst, 'reload schema';