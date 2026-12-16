-- ============================================================================
-- 003: ENDPOINTS REESCRITOS SIN p_user_id (identidad = auth.uid())
-- ⚠️ Cambia las firmas: despliega junto con el frontend nuevo.
-- ============================================================================

-- Se eliminan las firmas antiguas (si no, quedarían como sobrecargas inseguras)
DROP FUNCTION IF EXISTS public.create_question(BIGINT, INT, SMALLINT, TEXT, BOOLEAN, BIGINT);
DROP FUNCTION IF EXISTS public.create_answer(BIGINT, BIGINT, TEXT);
DROP FUNCTION IF EXISTS public.update_answer(BIGINT, BIGINT, TEXT);
DROP FUNCTION IF EXISTS public.delete_answer(BIGINT, BIGINT);

-- ---------------------------------------------------------------------------
-- PREGUNTAS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_question(
  p_category_id INT,
  p_frequency_id SMALLINT,
  p_question TEXT,
  p_is_anonymous BOOLEAN DEFAULT false,
  p_parent_question_id BIGINT DEFAULT NULL
)
RETURNS TABLE (
  question_id BIGINT,
  category_id INT,
  frequency_id SMALLINT,
  parent_question_id BIGINT,
  question TEXT,
  question_date TIMESTAMPTZ,
  status VARCHAR,
  is_anonymous BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid       BIGINT := public.current_app_user_id();
  v_author_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF p_question IS NULL OR char_length(trim(p_question)) = 0 THEN
    RAISE EXCEPTION 'La pregunta no puede estar vacía';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories c WHERE c.id = p_category_id) THEN
    RAISE EXCEPTION 'La categoría no existe';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.frequencies f WHERE f.id = p_frequency_id) THEN
    RAISE EXCEPTION 'La frecuencia no existe';
  END IF;

  IF p_parent_question_id IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM public.questions q WHERE q.id = p_parent_question_id) THEN
    RAISE EXCEPTION 'La pregunta padre no existe';
  END IF;

  INSERT INTO public.question_authors (user_id)
  VALUES (v_uid)
  RETURNING id INTO v_author_id;

  RETURN QUERY
  INSERT INTO public.questions (
    question_author_id, category_id, frequency_id,
    parent_question_id, question, is_anonymous
  )
  VALUES (
    v_author_id, p_category_id, p_frequency_id,
    p_parent_question_id, trim(p_question), COALESCE(p_is_anonymous, false)
  )
  RETURNING
    questions.id,
    questions.category_id,
    questions.frequency_id,
    questions.parent_question_id,
    questions.question,
    questions.question_date,
    questions.status,
    questions.is_anonymous;
END;
$$;

-- get_questions mantiene la firma; solo cambia a "requiere sesión"
CREATE OR REPLACE FUNCTION public.get_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL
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
  answers_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF public.current_app_user_id() IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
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
    (SELECT count(*) FROM public.answers a WHERE a.question_id = q.id)
  FROM public.questions q
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  LEFT JOIN public.users u ON u.id = qa.user_id
  WHERE (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  ORDER BY q.question_date DESC;
END;
$$;

-- ---------------------------------------------------------------------------
-- RESPUESTAS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_answer(
  p_question_id BIGINT,
  p_answer TEXT
)
RETURNS TABLE (
  answer_id BIGINT,
  question_id BIGINT,
  user_id BIGINT,
  answer TEXT,
  answer_date TIMESTAMPTZ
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

  IF public.current_role_name() NOT IN ('mentor', 'admin') THEN
    RAISE EXCEPTION 'Solo usuarios con rol mentor o admin pueden responder preguntas';
  END IF;

  IF p_answer IS NULL OR char_length(trim(p_answer)) = 0 THEN
    RAISE EXCEPTION 'La respuesta no puede estar vacía';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.questions q WHERE q.id = p_question_id) THEN
    RAISE EXCEPTION 'La pregunta especificada no existe';
  END IF;

  -- Primero se inserta; si algo falla, no se toca el estado de la pregunta
  RETURN QUERY
  INSERT INTO public.answers (question_id, user_id, answer)
  VALUES (p_question_id, v_uid, trim(p_answer))
  RETURNING
    answers.id,
    answers.question_id,
    answers.user_id,
    answers.answer,
    answers.answer_date;

  UPDATE public.questions q
  SET status = 'respondida'
  WHERE q.id = p_question_id AND q.status <> 'archivada';
END;
$$;

CREATE OR REPLACE FUNCTION public.get_answers_by_question(
  p_question_id BIGINT
)
RETURNS TABLE (
  answer_id BIGINT,
  question_id BIGINT,
  mentor_id BIGINT,
  mentor_name TEXT,
  answer TEXT,
  answer_date TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF public.current_app_user_id() IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  RETURN QUERY
  SELECT
    a.id,
    a.question_id,
    u.id,
    (u.name || ' ' || u.last_names)::TEXT,
    a.answer,
    a.answer_date
  FROM public.answers a
  INNER JOIN public.users u ON u.id = a.user_id
  WHERE a.question_id = p_question_id
  ORDER BY a.answer_date ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_answer(
  p_answer_id BIGINT,
  p_answer TEXT
)
RETURNS TABLE (
  answer_id BIGINT,
  question_id BIGINT,
  user_id BIGINT,
  answer TEXT,
  answer_date TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid      BIGINT := public.current_app_user_id();
  v_owner_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF p_answer IS NULL OR char_length(trim(p_answer)) = 0 THEN
    RAISE EXCEPTION 'La respuesta no puede estar vacía';
  END IF;

  SELECT a.user_id INTO v_owner_id FROM public.answers a WHERE a.id = p_answer_id;

  IF v_owner_id IS NULL THEN
    RAISE EXCEPTION 'La respuesta no existe';
  END IF;

  IF v_owner_id <> v_uid AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'No tienes permiso para editar esta respuesta';
  END IF;

  RETURN QUERY
  UPDATE public.answers
  SET answer = trim(p_answer),
      answer_date = now()
  WHERE answers.id = p_answer_id
  RETURNING
    answers.id,
    answers.question_id,
    answers.user_id,
    answers.answer,
    answers.answer_date;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_answer(
  p_answer_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid         BIGINT := public.current_app_user_id();
  v_owner_id    BIGINT;
  v_question_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  SELECT a.user_id, a.question_id INTO v_owner_id, v_question_id
  FROM public.answers a WHERE a.id = p_answer_id;

  IF v_owner_id IS NULL THEN
    RAISE EXCEPTION 'La respuesta no existe';
  END IF;

  IF v_owner_id <> v_uid AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'No tienes permiso para eliminar esta respuesta';
  END IF;

  DELETE FROM public.answers a WHERE a.id = p_answer_id;

  IF NOT EXISTS (SELECT 1 FROM public.answers a WHERE a.question_id = v_question_id) THEN
    UPDATE public.questions q
    SET status = 'pendiente'
    WHERE q.id = v_question_id AND q.status = 'respondida';
  END IF;

  RETURN true;
END;
$$;

-- ---------------------------------------------------------------------------
-- ADMIN: cambiar el rol de un usuario ya registrado (promociones)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_set_user_role(
  p_target_user_id BIGINT,
  p_role_name VARCHAR
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role_id      SMALLINT;
  v_current_role TEXT;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  SELECT r.id INTO v_role_id
  FROM public.roles r
  WHERE r.name = lower(trim(p_role_name));

  IF v_role_id IS NULL THEN
    RAISE EXCEPTION 'El rol especificado no es válido';
  END IF;

  SELECT r.name::TEXT INTO v_current_role
  FROM public.users u JOIN public.roles r ON r.id = u.role_id
  WHERE u.id = p_target_user_id;

  IF v_current_role IS NULL THEN
    RAISE EXCEPTION 'El usuario no existe';
  END IF;

  -- Evitar quedarse sin administradores
  IF v_current_role = 'admin'
     AND lower(trim(p_role_name)) <> 'admin'
     AND (SELECT count(*) FROM public.users u2
          JOIN public.roles r2 ON r2.id = u2.role_id
          WHERE r2.name = 'admin') <= 1 THEN
    RAISE EXCEPTION 'No puedes quitar el rol al último administrador';
  END IF;

  UPDATE public.users u SET role_id = v_role_id WHERE u.id = p_target_user_id;
  RETURN true;
END;
$$;