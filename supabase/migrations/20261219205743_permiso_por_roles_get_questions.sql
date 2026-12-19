-- ============================================================================
-- 009: get_questions PAGINADA Y SOLO PARA mentor / admin
--
-- Reemplaza la función anterior (que devolvía todo a cualquier usuario logueado).
-- Se elimina la firma vieja para no dejar una sobrecarga abierta: con dos versiones
-- de la misma función, PostgREST respondería PGRST203 (ambigüedad).
--
-- Los consultants siguen viendo sus propias preguntas con get_my_questions().
-- ============================================================================

--Si es que se va reconstruir la base de datos, no es necesario la intruccion de la linea siguiente
DROP FUNCTION IF EXISTS public.get_questions(VARCHAR, INT);

CREATE OR REPLACE FUNCTION public.get_questions(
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
  author_display_name TEXT,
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
      ELSE COALESCE(u.name || ' ' || u.last_names, 'Usuario eliminado')
    END,
    c.id,
    c.name,
    f.id,
    f.name,
    q.parent_question_id,
    (SELECT count(*) FROM public.answers a WHERE a.question_id = q.id),
    count(*) OVER ()
  FROM public.questions q
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  LEFT JOIN public.users u ON u.id = qa.user_id
  WHERE (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  -- id como desempate: sin él, filas con la misma fecha pueden repetirse u omitirse entre páginas
  ORDER BY q.question_date DESC, q.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_questions(VARCHAR, INT, INT, INT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.get_questions(VARCHAR, INT, INT, INT) TO authenticated;

NOTIFY pgrst, 'reload schema';