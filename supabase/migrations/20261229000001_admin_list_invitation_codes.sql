-- ============================================================================
-- 014: LISTADO PAGINADO DE CÓDIGOS DE INVITACIÓN (SOLO ADMIN)
--
-- Devuelve las invitaciones más recientes (ordenadas por id DESC), sin
-- exponer code_hash ni el código en texto plano. Por defecto retorna las
-- últimas 10; p_limit y p_offset permiten paginar más adelante.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.admin_list_invitation_codes(
  p_limit INT DEFAULT 10,
  p_offset INT DEFAULT 0
)
RETURNS TABLE (
  invitation_id BIGINT,
  max_uses INT,
  uses_count INT,
  expires_at TIMESTAMPTZ,
  created_by BIGINT,
  is_active BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_limit  INT := LEAST(GREATEST(COALESCE(p_limit, 10), 1), 100);
  v_offset INT := GREATEST(COALESCE(p_offset, 0), 0);
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  RETURN QUERY
  SELECT
    ic.id AS invitation_id,
    ic.max_uses,
    ic.uses_count,
    ic.expires_at,
    ic.created_by,
    ic.is_active
  FROM public.invitation_codes ic
  ORDER BY ic.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.admin_list_invitation_codes(INT, INT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_invitation_codes(INT, INT) TO authenticated;

NOTIFY pgrst, 'reload schema';
