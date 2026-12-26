-- ============================================================================
-- 012: get_questions y get_my_questions devuelven id y nombre de la frecuencia
--
-- Ambas funciones consultan public.frequencies mediante INNER JOIN sobre
-- questions.frequency_id y retornan:
--   * frequency_id   -> frequencies.id
--   * frequency_name -> frequencies.name
--
-- Se conserva la firma paginada, los filtros, la baja lógica (disabled = false)
-- y las validaciones de autenticación/rol de la migración 011.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. get_questions (solo mentor / admin)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL,
  p_limit INT DEFAULT 20,
  p_offset INT DEFAULT 0
)
RETURNS TABLE (
  question_id BIGINT,
  question TEXT,
  question_date TIMESTAMPTZ,
  status VARCHAR,
  is_anonymous BOOLEAN,
  author_display_name TEXT,
  category_id INT,
  category_name VARCHAR,
  frequency_id SMALLINT,
  frequency_name VARCHAR,
  parent_question_id BIGINT,
  answers_count BIGINT,
  total_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_limit  INT := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 100);
  v_offset INT := GREATEST(COALESCE(p_offset, 0), 0);
BEGIN
  IF public.current_app_user_id() IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF public.current_role_name() NOT IN ('mentor', 'admin') THEN
    RAISE EXCEPTION 'Solo usuarios con rol mentor o admin pueden ver todas las preguntas';
  END IF;

  RETURN QUERY
  SELECT
    q.id,
    q.question,
    q.question_date,
    q.status,
    q.is_anonymous,
    CASE
      WHEN q.is_anonymous THEN 'Anónimo'
      WHEN u.id IS NULL OR u.disabled THEN 'Usuario eliminado'
      ELSE COALESCE(u.name || ' ' || u.last_names, 'Usuario eliminado')
    END,
    c.id,
    c.name,
    f.id AS frequency_id,
    f.name AS frequency_name,
    q.parent_question_id,
    (
      SELECT count(*)
      FROM public.answers a
      WHERE a.question_id = q.id
        AND a.disabled = false
    ),
    count(*) OVER ()
  FROM public.questions q
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  LEFT JOIN public.users u ON u.id = qa.user_id
  WHERE q.disabled = false
    AND (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  ORDER BY q.question_date DESC, q.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. get_my_questions (preguntas del usuario autenticado)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL,
  p_limit INT DEFAULT 20,
  p_offset INT DEFAULT 0
)
RETURNS TABLE (
  question_id BIGINT,
  question TEXT,
  question_date TIMESTAMPTZ,
  status VARCHAR,
  is_anonymous BOOLEAN,
  category_id INT,
  category_name VARCHAR,
  frequency_id SMALLINT,
  frequency_name VARCHAR,
  parent_question_id BIGINT,
  answers_count BIGINT,
  total_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid    BIGINT := public.current_app_user_id();
  v_limit  INT := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 100);
  v_offset INT := GREATEST(COALESCE(p_offset, 0), 0);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  RETURN QUERY
  SELECT
    q.id,
    q.question,
    q.question_date,
    q.status,
    q.is_anonymous,
    c.id,
    c.name,
    f.id AS frequency_id,
    f.name AS frequency_name,
    q.parent_question_id,
    (
      SELECT count(*)
      FROM public.answers a
      WHERE a.question_id = q.id
        AND a.disabled = false
    ),
    count(*) OVER ()
  FROM public.questions q
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  WHERE qa.user_id = v_uid
    AND q.disabled = false
    AND (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  ORDER BY q.question_date DESC, q.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Permisos
-- ---------------------------------------------------------------------------
REVOKE EXECUTE ON FUNCTION public.get_questions(VARCHAR, INT, INT, INT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_questions(VARCHAR, INT, INT, INT) TO authenticated;

REVOKE EXECUTE ON FUNCTION public.get_my_questions(VARCHAR, INT, INT, INT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_my_questions(VARCHAR, INT, INT, INT) TO authenticated;

NOTIFY pgrst, 'reload schema';
