-- ============================================================================
-- 008: PREGUNTAS DEL USUARIO LOGUEADO
-- Incluye sus preguntas anónimas (solo él puede verlas como suyas).
-- La identidad sale de auth.uid(); no recibe ningún id de usuario.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_my_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL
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
  answers_count BIGINT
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

  RETURN QUERY
  SELECT
    q.id,
    q.question,
    q.question_date,
    q.status,
    q.is_anonymous,
    c.id,
    c.name,
    f.id,
    f.name,
    q.parent_question_id,
    (SELECT count(*) FROM public.answers a WHERE a.question_id = q.id)
  FROM public.questions q
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  WHERE qa.user_id = v_uid
    AND (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  ORDER BY q.question_date DESC;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_my_questions(VARCHAR, INT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_my_questions(VARCHAR, INT) TO authenticated;

NOTIFY pgrst, 'reload schema';