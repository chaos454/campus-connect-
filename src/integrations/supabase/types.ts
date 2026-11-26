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
  public: {
    Tables: {
      colleges: {
        Row: {
          city: string | null
          created_at: string
          domain: string
          id: string
          name: string
          short_name: string
        }
        Insert: {
          city?: string | null
          created_at?: string
          domain: string
          id?: string
          name: string
          short_name: string
        }
        Update: {
          city?: string | null
          created_at?: string
          domain?: string
          id?: string
          name?: string
          short_name?: string
        }
        Relationships: []
      }
      connections: {
        Row: {
          addressee_id: string
          created_at: string
          id: string
          requester_id: string
          status: string
        }
        Insert: {
          addressee_id: string
          created_at?: string
          id?: string
          requester_id: string
          status?: string
        }
        Update: {
          addressee_id?: string
          created_at?: string
          id?: string
          requester_id?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "connections_addressee_id_fkey"
            columns: ["addressee_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "connections_requester_id_fkey"
            columns: ["requester_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      event_rsvps: {
        Row: {
          event_id: string
          user_id: string
        }
        Insert: {
          event_id: string
          user_id?: string
        }
        Update: {
          event_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "event_rsvps_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "event_rsvps_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      events: {
        Row: {
          college_id: string
          created_at: string
          created_by: string
          description: string | null
          id: string
          location: string | null
          starts_at: string
          title: string
          visibility: string
        }
        Insert: {
          college_id?: string
          created_at?: string
          created_by?: string
          description?: string | null
          id?: string
          location?: string | null
          starts_at: string
          title: string
          visibility?: string
        }
        Update: {
          college_id?: string
          created_at?: string
          created_by?: string
          description?: string | null
          id?: string
          location?: string | null
          starts_at?: string
          title?: string
          visibility?: string
        }
        Relationships: [
          {
            foreignKeyName: "events_college_id_fkey"
            columns: ["college_id"]
            isOneToOne: false
            referencedRelation: "colleges"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "events_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      group_members: {
        Row: {
          created_at: string
          group_id: string
          user_id: string
        }
        Insert: {
          created_at?: string
          group_id: string
          user_id?: string
        }
        Update: {
          created_at?: string
          group_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "group_members_group_id_fkey"
            columns: ["group_id"]
            isOneToOne: false
            referencedRelation: "groups"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "group_members_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      groups: {
        Row: {
          college_id: string
          created_at: string
          created_by: string
          description: string | null
          id: string
          kind: string
          name: string
          tags: string[]
          visibility: string
        }
        Insert: {
          college_id?: string
          created_at?: string
          created_by?: string
          description?: string | null
          id?: string
          kind: string
          name: string
          tags?: string[]
          visibility?: string
        }
        Update: {
          college_id?: string
          created_at?: string
          created_by?: string
          description?: string | null
          id?: string
          kind?: string
          name?: string
          tags?: string[]
          visibility?: string
        }
        Relationships: [
          {
            foreignKeyName: "groups_college_id_fkey"
            columns: ["college_id"]
            isOneToOne: false
            referencedRelation: "colleges"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "groups_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      messages: {
        Row: {
          body: string
          created_at: string
          id: string
          recipient_id: string
          sender_id: string
        }
        Insert: {
          body: string
          created_at?: string
          id?: string
          recipient_id: string
          sender_id?: string
        }
        Update: {
          body?: string
          created_at?: string
          id?: string
          recipient_id?: string
          sender_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "messages_recipient_id_fkey"
            columns: ["recipient_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "messages_sender_id_fkey"
            columns: ["sender_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      post_comments: {
        Row: {
          author_id: string
          body: string
          created_at: string
          id: string
          post_id: string
        }
        Insert: {
          author_id?: string
          body: string
          created_at?: string
          id?: string
          post_id: string
        }
        Update: {
          author_id?: string
          body?: string
          created_at?: string
          id?: string
          post_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "post_comments_author_id_fkey"
            columns: ["author_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "post_comments_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "posts"
            referencedColumns: ["id"]
          },
        ]
      }
      post_likes: {
        Row: {
          post_id: string
          user_id: string
        }
        Insert: {
          post_id: string
          user_id?: string
        }
        Update: {
          post_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "post_likes_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "posts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "post_likes_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      posts: {
        Row: {
          author_id: string
          body: string
          college_id: string
          created_at: string
          id: string
          image_url: string | null
          visibility: string
        }
        Insert: {
          author_id?: string
          body: string
          college_id?: string
          created_at?: string
          id?: string
          image_url?: string | null
          visibility?: string
        }
        Update: {
          author_id?: string
          body?: string
          college_id?: string
          created_at?: string
          id?: string
          image_url?: string | null
          visibility?: string
        }
        Relationships: [
          {
            foreignKeyName: "posts_author_id_fkey"
            columns: ["author_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "posts_college_id_fkey"
            columns: ["college_id"]
            isOneToOne: false
            referencedRelation: "colleges"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          avatar_url: string | null
          bio: string | null
          branch: string | null
          college_id: string
          created_at: string
          discoverable: boolean
          discovery_scope: string
          full_name: string
          id: string
          interests: string[]
          skills: string[]
          looking_for: string[]
          relationship_status: string | null
          show_relationship: boolean
          updated_at: string
          username: string
          year: number | null
        }
        Insert: {
          avatar_url?: string | null
          bio?: string | null
          branch?: string | null
          college_id: string
          created_at?: string
          discoverable?: boolean
          discovery_scope?: string
          full_name: string
          id: string
          interests?: string[]
          skills?: string[]
          looking_for?: string[]
          relationship_status?: string | null
          show_relationship?: boolean
          updated_at?: string
          username: string
          year?: number | null
        }
        Update: {
          avatar_url?: string | null
          bio?: string | null
          branch?: string | null
          college_id?: string
          created_at?: string
          discoverable?: boolean
          discovery_scope?: string
          full_name?: string
          id?: string
          interests?: string[]
          skills?: string[]
          looking_for?: string[]
          relationship_status?: string | null
          show_relationship?: boolean
          updated_at?: string
          username?: string
          year?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "profiles_college_id_fkey"
            columns: ["college_id"]
            isOneToOne: false
            referencedRelation: "colleges"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      are_connected: { Args: { _other: string }; Returns: boolean }
      campus_people: {
        Args: { _ids: string[] }
        Returns: {
          branch: string
          full_name: string
          id: string
          username: string
          year: number
        }[]
      }
      campus_people_v2: {
        Args: { _ids: string[] }
        Returns: {
          avatar_url: string
          branch: string
          college_name: string
          college_short_name: string
          full_name: string
          id: string
          username: string
          year: number
        }[]
      }
      campus_student: {
        Args: { _username: string }
        Returns: {
          bio: string
          branch: string
          connection_status: string
          full_name: string
          id: string
          interests: string[]
          is_requester: boolean
          looking_for: string[]
          relationship_status: string
          username: string
          year: number
        }[]
      }
      campus_students: {
        Args: { _limit?: number; _search?: string }
        Returns: {
          bio: string
          branch: string
          connection_status: string
          full_name: string
          id: string
          interests: string[]
          is_requester: boolean
          looking_for: string[]
          relationship_status: string
          shared: number
          username: string
          year: number
        }[]
      }
      campus_students_v2: {
        Args: { _limit?: number; _search?: string }
        Returns: {
          avatar_url: string
          bio: string
          branch: string
          college_name: string
          college_short_name: string
          connection_status: string
          full_name: string
          id: string
          interests: string[]
          is_requester: boolean
          looking_for: string[]
          relationship_status: string
          shared: number
          username: string
          year: number
        }[]
      }
      explore_student: {
        Args: { _username: string }
        Returns: {
          avatar_url: string
          bio: string
          branch: string
          college_id: string
          college_name: string
          college_short_name: string
          connection_status: string
          full_name: string
          id: string
          interests: string[]
          is_requester: boolean
          looking_for: string[]
          skills: string[]
          username: string
          year: number
        }[]
      }
      explore_students: {
        Args: { _branch?: string; _college?: string; _interest?: string; _limit?: number; _offset?: number; _search?: string; _year?: number }
        Returns: {
          avatar_url: string
          bio: string
          branch: string
          college_id: string
          college_name: string
          college_short_name: string
          connection_status: string
          full_name: string
          id: string
          interests: string[]
          is_requester: boolean
          looking_for: string[]
          shared: number
          skills: string[]
          username: string
          year: number
        }[]
      }
      block_student: { Args: { _other: string }; Returns: undefined }
      unblock_student: { Args: { _other: string }; Returns: undefined }
      my_blocked_students: { Args: never; Returns: { college_short_name: string; full_name: string; id: string; username: string }[] }
      report_student: { Args: { _other: string; _reason: string }; Returns: undefined }
      report_community_content: { Args: { _id: string; _kind: string; _reason: string }; Returns: undefined }
      college_for_email: { Args: { _email: string }; Returns: string }
      lookup_college_for_email: {
        Args: { _email: string }
        Returns: { domain: string; id: string; name: string; short_name: string }[]
      }
      in_my_college: { Args: { _profile: string }; Returns: boolean }
      my_college: { Args: never; Returns: string }
      my_connections: {
        Args: never
        Returns: {
          branch: string
          connection_id: string
          full_name: string
          id: string
          incoming: boolean
          status: string
          username: string
          year: number
        }[]
      }
      my_connections_v2: {
        Args: never
        Returns: {
          avatar_url: string
          branch: string
          college_name: string
          college_short_name: string
          connection_id: string
          full_name: string
          id: string
          incoming: boolean
          status: string
          username: string
          year: number
        }[]
      }
      anonymous_chat_match: { Args: never; Returns: Json }
      anonymous_chat_resume: { Args: never; Returns: Json }
      anonymous_chat_send: { Args: { _body: string; _room: string }; Returns: undefined }
      anonymous_chat_read: {
        Args: { _room: string }
        Returns: { alias: string; body: string; created_at: string; id: string; mine: boolean }[]
      }
      anonymous_chat_consent: { Args: { _room: string }; Returns: Json }
      anonymous_chat_end: { Args: { _room: string; _skip?: boolean }; Returns: undefined }
      anonymous_chat_cancel: { Args: never; Returns: undefined }
      anonymous_chat_block: { Args: { _room: string }; Returns: undefined }
      anonymous_chat_report: { Args: { _reason: string; _room: string }; Returns: undefined }
      random_connect_match: { Args: { _topics?: string[] }; Returns: Json }
      random_connect_resume: { Args: never; Returns: Json }
      random_connect_end: { Args: { _session: string; _skip?: boolean }; Returns: undefined }
      random_connect_leave: { Args: never; Returns: undefined }
      random_connect_report: { Args: { _reason: string; _session: string }; Returns: undefined }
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
  public: {
    Enums: {},
  },
} as const
