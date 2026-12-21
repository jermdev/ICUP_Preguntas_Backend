-- ============================================================================
-- 009: ACTUALIZAR EL PERFIL DEL USUARIO LOGUEADO
-- Solo permite editar name y last_names. El correo y el rol siguen siendo
-- gestionados por la administración. La identidad sale de auth.uid().
-- ============================================================================

CREATE OR REPLACE FUNCTION public.update_my_profile(
  p_name TEXT,
  p_last_names TEXT
)
RETURNS TABLE (
  user_id BIGINT,
  name VARCHAR,
  last_names VARCHAR,
  email VARCHAR,
  role_name VARCHAR
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid BIGINT := public.current_app_user_id();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF p_name IS NULL OR char_length(trim(p_name)) = 0 THEN
    RAISE EXCEPTION 'El nombre no puede estar vacío';
  END IF;

  UPDATE public.users u
  SET name = trim(p_name),
      last_names = COALESCE(trim(p_last_names), '')
  WHERE u.id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perfil no encontrado';
  END IF;

  RETURN QUERY
  SELECT
    u.id,
    u.name,
    u.last_names,
    u.email,
    r.name
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  WHERE u.id = v_uid
  LIMIT 1;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.update_my_profile(TEXT, TEXT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.update_my_profile(TEXT, TEXT) TO authenticated;

NOTIFY pgrst, 'reload schema';
