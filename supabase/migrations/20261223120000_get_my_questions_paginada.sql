-- ============================================================================
-- 010: get_my_questions PAGINADA
--
-- Agrega p_limit y p_offset para paginar las preguntas del usuario logueado.
-- Se elimina la firma vieja para no dejar una sobrecarga abierta: con dos
-- versiones de la misma función, PostgREST respondería PGRST203 (ambigüedad).
-- ============================================================================

-- Si se va a reconstruir la base de datos desde cero, esta línea no es necesaria
DROP FUNCTION IF EXISTS public.get_my_questions(VARCHAR, INT);

CREATE OR REPLACE FUNCTION public.get_my_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL,
  p_limit INT DEFAULT 20,       -- tamaño de página (se limita a 1..100)
  p_offset INT DEFAULT 0        -- filas a saltar (mínimo 0)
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
  total_count BIGINT            -- total de filas que cumplen el filtro (todas las páginas)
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
    f.id,
    f.name,
    q.parent_question_id,
    (SELECT count(*) FROM public.answers a WHERE a.question_id = q.id),
    count(*) OVER ()
  FROM public.questions q
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  WHERE qa.user_id = v_uid
    AND (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  -- id como desempate: sin él, filas con la misma fecha pueden repetirse u omitirse entre páginas
  ORDER BY q.question_date DESC, q.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_my_questions(VARCHAR, INT, INT, INT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_my_questions(VARCHAR, INT, INT, INT) TO authenticated;

NOTIFY pgrst, 'reload schema';
