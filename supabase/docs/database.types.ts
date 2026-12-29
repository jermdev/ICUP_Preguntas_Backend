export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.18"
  }
  graphql_public: {
    Tables: {
      [_ in never]: never
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      graphql: {
        Args: {
          extensions?: Json
          operationName?: string
          query?: string
          variables?: Json
        }
        Returns: Json
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
  public: {
    Tables: {
      answers: {
        Row: {
          answer: string
          answer_date: string
          disabled: boolean
          id: number
          question_id: number
          user_id: number
        }
        ComputedFields: never
        Insert: {
          answer: string
          answer_date?: string
          disabled?: boolean
          id?: number
          question_id: number
          user_id: number
        }
        Update: {
          answer?: string
          answer_date?: string
          disabled?: boolean
          id?: number
          question_id?: number
          user_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "answers_question_id_fkey"
            columns: ["question_id"]
            isOneToOne: false
            referencedRelation: "questions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "answers_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
        ]
      }
      categories: {
        Row: {
          id: number
          name: string
        }
        ComputedFields: never
        Insert: {
          id?: number
          name: string
        }
        Update: {
          id?: number
          name?: string
        }
        Relationships: []
      }
      family_groups: {
        Row: {
          id: number
          name: string
        }
        ComputedFields: never
        Insert: {
          id?: number
          name: string
        }
        Update: {
          id?: number
          name?: string
        }
        Relationships: []
      }
      frequencies: {
        Row: {
          id: number
          name: string
        }
        ComputedFields: never
        Insert: {
          id?: number
          name: string
        }
        Update: {
          id?: number
          name?: string
        }
        Relationships: []
      }
      invitation_codes: {
        Row: {
          code_hash: string
          created_by: number | null
          expires_at: string
          id: number
          is_active: boolean
          max_uses: number
          uses_count: number
        }
        ComputedFields: never
        Insert: {
          code_hash: string
          created_by?: number | null
          expires_at: string
          id?: number
          is_active?: boolean
          max_uses: number
          uses_count?: number
        }
        Update: {
          code_hash?: string
          created_by?: number | null
          expires_at?: string
          id?: number
          is_active?: boolean
          max_uses?: number
          uses_count?: number
        }
        Relationships: [
          {
            foreignKeyName: "invitation_codes_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
        ]
      }
      Preguntas: {
        Row: {
          Fecha_Respuesta: string
          Frecuecia_pregunta: string
          id: number
          pregunta: string
          Tema_pregunta: string
        }
        ComputedFields: never
        Insert: {
          Fecha_Respuesta: string
          Frecuecia_pregunta: string
          id?: number
          pregunta: string
          Tema_pregunta: string
        }
        Update: {
          Fecha_Respuesta?: string
          Frecuecia_pregunta?: string
          id?: number
          pregunta?: string
          Tema_pregunta?: string
        }
        Relationships: []
      }
      question_authors: {
        Row: {
          id: number
          user_id: number | null
        }
        ComputedFields: never
        Insert: {
          id?: number
          user_id?: number | null
        }
        Update: {
          id?: number
          user_id?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "question_authors_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
        ]
      }
      questions: {
        Row: {
          category_id: number
          disabled: boolean
          frequency_id: number
          id: number
          is_anonymous: boolean
          parent_question_id: number | null
          question: string
          question_author_id: number
          question_date: string
          status: string
        }
        ComputedFields: never
        Insert: {
          category_id: number
          disabled?: boolean
          frequency_id: number
          id?: number
          is_anonymous?: boolean
          parent_question_id?: number | null
          question: string
          question_author_id: number
          question_date?: string
          status?: string
        }
        Update: {
          category_id?: number
          disabled?: boolean
          frequency_id?: number
          id?: number
          is_anonymous?: boolean
          parent_question_id?: number | null
          question?: string
          question_author_id?: number
          question_date?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "questions_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "categories"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "questions_frequency_id_fkey"
            columns: ["frequency_id"]
            isOneToOne: false
            referencedRelation: "frequencies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "questions_parent_question_id_fkey"
            columns: ["parent_question_id"]
            isOneToOne: false
            referencedRelation: "questions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "questions_question_author_id_fkey"
            columns: ["question_author_id"]
            isOneToOne: true
            referencedRelation: "question_authors"
            referencedColumns: ["id"]
          },
        ]
      }
      roles: {
        Row: {
          id: number
          name: string
        }
        ComputedFields: never
        Insert: {
          id?: number
          name: string
        }
        Update: {
          id?: number
          name?: string
        }
        Relationships: []
      }
      users: {
        Row: {
          auth_id: string
          disabled: boolean
          email: string
          family_group_id: number | null
          id: number
          last_names: string
          name: string
          registration_date: string
          role_id: number
        }
        ComputedFields: never
        Insert: {
          auth_id: string
          disabled?: boolean
          email: string
          family_group_id?: number | null
          id?: number
          last_names: string
          name: string
          registration_date?: string
          role_id: number
        }
        Update: {
          auth_id?: string
          disabled?: boolean
          email?: string
          family_group_id?: number | null
          id?: number
          last_names?: string
          name?: string
          registration_date?: string
          role_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "users_family_group_id_fkey"
            columns: ["family_group_id"]
            isOneToOne: false
            referencedRelation: "family_groups"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "users_role_id_fkey"
            columns: ["role_id"]
            isOneToOne: false
            referencedRelation: "roles"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      admin_create_invitation_code: {
        Args: { p_expires_at: string; p_max_uses: number }
        Returns: {
          code: string
          expires_at: string
          invitation_id: number
          max_uses: number
        }[]
      }
      admin_delete_user: {
        Args: { p_target_user_id: number }
        Returns: boolean
      }
      admin_revoke_invitation_code: {
        Args: { p_invitation_id: number }
        Returns: boolean
      }
      admin_set_user_role: {
        Args: { p_role_name: string; p_target_user_id: number }
        Returns: boolean
      }
      create_answer: {
        Args: { p_answer: string; p_question_id: number }
        Returns: {
          answer: string
          answer_date: string
          answer_id: number
          question_id: number
          user_id: number
        }[]
      }
      create_question: {
        Args: {
          p_category_id: number
          p_frequency_id: number
          p_is_anonymous?: boolean
          p_parent_question_id?: number
          p_question: string
        }
        Returns: {
          category_id: number
          frequency_id: number
          is_anonymous: boolean
          parent_question_id: number
          question: string
          question_date: string
          question_id: number
          status: string
        }[]
      }
      current_app_user_id: { Args: Record<PropertyKey, never>; Returns: number }
      current_role_name: { Args: Record<PropertyKey, never>; Returns: string }
      delete_answer: { Args: { p_answer_id: number }; Returns: boolean }
      delete_question: { Args: { p_question_id: number }; Returns: boolean }
      get_answers_by_question: {
        Args: { p_question_id: number }
        Returns: {
          answer: string
          answer_date: string
          answer_id: number
          mentor_id: number
          mentor_name: string
          question_id: number
        }[]
      }
      get_my_profile: {
        Args: Record<PropertyKey, never>
        Returns: {
          email: string
          family_group_id: number
          family_group_name: string
          last_names: string
          name: string
          role_name: string
          user_id: number
        }[]
      }
      get_my_questions: {
        Args: {
          p_category_id?: number
          p_limit?: number
          p_offset?: number
          p_status?: string
        }
        Returns: {
          answers_count: number
          category_id: number
          category_name: string
          frequency_id: number
          frequency_name: string
          is_anonymous: boolean
          parent_question_id: number
          question: string
          question_date: string
          question_id: number
          status: string
          total_count: number
        }[]
      }
      get_questions: {
        Args: {
          p_category_id?: number
          p_limit?: number
          p_offset?: number
          p_status?: string
        }
        Returns: {
          answers_count: number
          author_display_name: string
          category_id: number
          category_name: string
          frequency_id: number
          frequency_name: string
          is_anonymous: boolean
          parent_question_id: number
          question: string
          question_date: string
          question_id: number
          status: string
          total_count: number
        }[]
      }
      is_admin: { Args: Record<PropertyKey, never>; Returns: boolean }
      update_answer: {
        Args: { p_answer: string; p_answer_id: number }
        Returns: {
          answer: string
          answer_date: string
          answer_id: number
          question_id: number
          user_id: number
        }[]
      }
      update_my_profile: {
        Args: { p_last_names: string; p_name: string }
        Returns: {
          email: string
          last_names: string
          name: string
          role_name: string
          user_id: number
        }[]
      }
      validate_and_consume_invitation: {
        Args: { p_code: string }
        Returns: number
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  graphql_public: {
    Enums: {},
  },
  public: {
    Enums: {},
  },
} as const
