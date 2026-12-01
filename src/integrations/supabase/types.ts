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
    PostgrestVersion: "17.1"
  }
  public: {
    Tables: {
      chat_attachments: {
        Row: {
          created_at: string
          height: number | null
          id: string
          message_id: string
          mime_type: string
          size_bytes: number
          storage_path: string
          uploader_id: string | null
          width: number | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          height?: number | null
          id?: string
          message_id: string
          mime_type: string
          size_bytes: number
          storage_path: string
          uploader_id?: string | null
          width?: number | null
        }
        Update: {
          created_at?: string
          height?: number | null
          id?: string
          message_id?: string
          mime_type?: string
          size_bytes?: number
          storage_path?: string
          uploader_id?: string | null
          width?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "chat_attachments_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "chat_messages"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_attachments_uploader_id_fkey"
            columns: ["uploader_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_conversation_members: {
        Row: {
          conversation_id: string
          hidden_at: string | null
          joined_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          conversation_id: string
          hidden_at?: string | null
          joined_at?: string
          user_id: string
        }
        Update: {
          conversation_id?: string
          hidden_at?: string | null
          joined_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_conversation_members_conversation_id_fkey"
            columns: ["conversation_id"]
            isOneToOne: false
            referencedRelation: "chat_conversations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_conversation_members_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_conversations: {
        Row: {
          created_at: string
          id: string
          last_message_at: string | null
          pair_key: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          last_message_at?: string | null
          pair_key: string
        }
        Update: {
          created_at?: string
          id?: string
          last_message_at?: string | null
          pair_key?: string
        }
        Relationships: []
      }
      chat_guest_sessions: {
        Row: {
          created_at: string
          expires_at: string
          gender: string | null
          id: string
          ip_hash: string | null
          last_seen_at: string
          nickname: string
          revoked_at: string | null
          token_hash: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          expires_at?: string
          gender?: string | null
          id?: string
          ip_hash?: string | null
          last_seen_at?: string
          nickname: string
          revoked_at?: string | null
          token_hash: string
        }
        Update: {
          created_at?: string
          expires_at?: string
          gender?: string | null
          id?: string
          ip_hash?: string | null
          last_seen_at?: string
          nickname?: string
          revoked_at?: string | null
          token_hash?: string
        }
        Relationships: []
      }
      chat_message_reactions: {
        Row: {
          created_at: string
          emoji: string
          message_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          emoji: string
          message_id: string
          user_id: string
        }
        Update: {
          created_at?: string
          emoji?: string
          message_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_message_reactions_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "chat_messages"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_message_reactions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_messages: {
        Row: {
          body: string | null
          client_message_id: string
          conversation_id: string | null
          created_at: string
          deleted_at: string | null
          deleted_by: string | null
          edited_at: string | null
          id: string
          kind: string
          reply_to_id: string | null
          room_id: string | null
          sender_avatar_url: string | null
          sender_guest_id: string | null
          sender_name: string
          sender_user_id: string | null
          seq: number
        }
        ComputedFields: never
        Insert: {
          body?: string | null
          client_message_id: string
          conversation_id?: string | null
          created_at?: string
          deleted_at?: string | null
          deleted_by?: string | null
          edited_at?: string | null
          id?: string
          kind?: string
          reply_to_id?: string | null
          room_id?: string | null
          sender_avatar_url?: string | null
          sender_guest_id?: string | null
          sender_name: string
          sender_user_id?: string | null
          seq?: never
        }
        Update: {
          body?: string | null
          client_message_id?: string
          conversation_id?: string | null
          created_at?: string
          deleted_at?: string | null
          deleted_by?: string | null
          edited_at?: string | null
          id?: string
          kind?: string
          reply_to_id?: string | null
          room_id?: string | null
          sender_avatar_url?: string | null
          sender_guest_id?: string | null
          sender_name?: string
          sender_user_id?: string | null
          seq?: never
        }
        Relationships: [
          {
            foreignKeyName: "chat_messages_conversation_id_fkey"
            columns: ["conversation_id"]
            isOneToOne: false
            referencedRelation: "chat_conversations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_messages_deleted_by_fkey"
            columns: ["deleted_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_messages_reply_to_id_fkey"
            columns: ["reply_to_id"]
            isOneToOne: false
            referencedRelation: "chat_messages"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_messages_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_messages_sender_guest_id_fkey"
            columns: ["sender_guest_id"]
            isOneToOne: false
            referencedRelation: "chat_guest_sessions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_messages_sender_user_id_fkey"
            columns: ["sender_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_moderation_actions: {
        Row: {
          action: Database["public"]["Enums"]["chat_mod_action"]
          actor_user_id: string | null
          created_at: string
          expires_at: string | null
          id: string
          message_id: string | null
          reason: string | null
          room_id: string | null
          target_guest_id: string | null
          target_user_id: string | null
        }
        ComputedFields: never
        Insert: {
          action: Database["public"]["Enums"]["chat_mod_action"]
          actor_user_id?: string | null
          created_at?: string
          expires_at?: string | null
          id?: string
          message_id?: string | null
          reason?: string | null
          room_id?: string | null
          target_guest_id?: string | null
          target_user_id?: string | null
        }
        Update: {
          action?: Database["public"]["Enums"]["chat_mod_action"]
          actor_user_id?: string | null
          created_at?: string
          expires_at?: string | null
          id?: string
          message_id?: string | null
          reason?: string | null
          room_id?: string | null
          target_guest_id?: string | null
          target_user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "chat_moderation_actions_actor_user_id_fkey"
            columns: ["actor_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_moderation_actions_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "chat_messages"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_moderation_actions_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_moderation_actions_target_guest_id_fkey"
            columns: ["target_guest_id"]
            isOneToOne: false
            referencedRelation: "chat_guest_sessions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_moderation_actions_target_user_id_fkey"
            columns: ["target_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_rate_buckets: {
        Row: {
          bucket_key: string
          hits: number
          window_start: string
        }
        ComputedFields: never
        Insert: {
          bucket_key: string
          hits: number
          window_start: string
        }
        Update: {
          bucket_key?: string
          hits?: number
          window_start?: string
        }
        Relationships: []
      }
      chat_rate_limit_settings: {
        Row: {
          action: string
          max_count: number
          updated_at: string
          updated_by: string | null
          window_seconds: number
        }
        ComputedFields: never
        Insert: {
          action: string
          max_count: number
          updated_at?: string
          updated_by?: string | null
          window_seconds: number
        }
        Update: {
          action?: string
          max_count?: number
          updated_at?: string
          updated_by?: string | null
          window_seconds?: number
        }
        Relationships: [
          {
            foreignKeyName: "chat_rate_limit_settings_updated_by_fkey"
            columns: ["updated_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_read_pointers: {
        Row: {
          conversation_id: string | null
          id: string
          last_read_seq: number
          read_at: string
          room_id: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          conversation_id?: string | null
          id?: string
          last_read_seq?: number
          read_at?: string
          room_id?: string | null
          user_id: string
        }
        Update: {
          conversation_id?: string | null
          id?: string
          last_read_seq?: number
          read_at?: string
          room_id?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_read_pointers_conversation_id_fkey"
            columns: ["conversation_id"]
            isOneToOne: false
            referencedRelation: "chat_conversations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_read_pointers_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_read_pointers_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_reports: {
        Row: {
          created_at: string
          handled_by: string | null
          id: string
          message_id: string | null
          reason: string
          reported_guest_id: string | null
          reported_user_id: string | null
          reporter_user_id: string
          resolved_at: string | null
          status: Database["public"]["Enums"]["chat_report_status"]
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          handled_by?: string | null
          id?: string
          message_id?: string | null
          reason: string
          reported_guest_id?: string | null
          reported_user_id?: string | null
          reporter_user_id: string
          resolved_at?: string | null
          status?: Database["public"]["Enums"]["chat_report_status"]
        }
        Update: {
          created_at?: string
          handled_by?: string | null
          id?: string
          message_id?: string | null
          reason?: string
          reported_guest_id?: string | null
          reported_user_id?: string | null
          reporter_user_id?: string
          resolved_at?: string | null
          status?: Database["public"]["Enums"]["chat_report_status"]
        }
        Relationships: [
          {
            foreignKeyName: "chat_reports_handled_by_fkey"
            columns: ["handled_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_reports_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "chat_messages"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_reports_reported_guest_id_fkey"
            columns: ["reported_guest_id"]
            isOneToOne: false
            referencedRelation: "chat_guest_sessions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_reports_reported_user_id_fkey"
            columns: ["reported_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_reports_reporter_user_id_fkey"
            columns: ["reporter_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_restrictions: {
        Row: {
          created_at: string
          created_by: string | null
          expires_at: string | null
          guest_session_id: string | null
          id: string
          kind: Database["public"]["Enums"]["chat_restriction"]
          reason: string | null
          revoked_at: string | null
          room_id: string | null
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by?: string | null
          expires_at?: string | null
          guest_session_id?: string | null
          id?: string
          kind: Database["public"]["Enums"]["chat_restriction"]
          reason?: string | null
          revoked_at?: string | null
          room_id?: string | null
          user_id?: string | null
        }
        Update: {
          created_at?: string
          created_by?: string | null
          expires_at?: string | null
          guest_session_id?: string | null
          id?: string
          kind?: Database["public"]["Enums"]["chat_restriction"]
          reason?: string | null
          revoked_at?: string | null
          room_id?: string | null
          user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "chat_restrictions_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_restrictions_guest_session_id_fkey"
            columns: ["guest_session_id"]
            isOneToOne: false
            referencedRelation: "chat_guest_sessions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_restrictions_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_restrictions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_room_members: {
        Row: {
          joined_at: string
          role: Database["public"]["Enums"]["chat_room_role"]
          room_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          joined_at?: string
          role?: Database["public"]["Enums"]["chat_room_role"]
          room_id: string
          user_id: string
        }
        Update: {
          joined_at?: string
          role?: Database["public"]["Enums"]["chat_room_role"]
          room_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_room_members_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_room_members_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_room_secrets: {
        Row: {
          password_hash: string
          room_id: string
        }
        ComputedFields: never
        Insert: {
          password_hash: string
          room_id: string
        }
        Update: {
          password_hash?: string
          room_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_room_secrets_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: true
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_rooms: {
        Row: {
          allow_guests: boolean
          archived_at: string | null
          created_at: string
          description: string | null
          id: string
          is_lobby: boolean
          name: string
          owner_id: string | null
          slug: string
          sort_order: number
          topic: string | null
          updated_at: string
          visibility: Database["public"]["Enums"]["chat_room_visibility"]
        }
        ComputedFields: never
        Insert: {
          allow_guests?: boolean
          archived_at?: string | null
          created_at?: string
          description?: string | null
          id?: string
          is_lobby?: boolean
          name: string
          owner_id?: string | null
          slug: string
          sort_order?: number
          topic?: string | null
          updated_at?: string
          visibility?: Database["public"]["Enums"]["chat_room_visibility"]
        }
        Update: {
          allow_guests?: boolean
          archived_at?: string | null
          created_at?: string
          description?: string | null
          id?: string
          is_lobby?: boolean
          name?: string
          owner_id?: string | null
          slug?: string
          sort_order?: number
          topic?: string | null
          updated_at?: string
          visibility?: Database["public"]["Enums"]["chat_room_visibility"]
        }
        Relationships: [
          {
            foreignKeyName: "chat_rooms_owner_id_fkey"
            columns: ["owner_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_settings: {
        Row: {
          dm_allow_nobody_option: boolean
          dm_default_privacy: Database["public"]["Enums"]["chat_dm_privacy"]
          guest_access_enabled: boolean
          guest_session_hours: number
          id: boolean
          kick_minutes: number
          message_edit_mode: Database["public"]["Enums"]["chat_edit_mode"]
          message_edit_window_minutes: number
          new_public_rooms_allow_guests: boolean
          private_room_creation: Database["public"]["Enums"]["chat_private_room_creation"]
          private_room_join: Database["public"]["Enums"]["chat_private_room_join"]
          updated_at: string
          updated_by: string | null
        }
        ComputedFields: never
        Insert: {
          dm_allow_nobody_option?: boolean
          dm_default_privacy?: Database["public"]["Enums"]["chat_dm_privacy"]
          guest_access_enabled?: boolean
          guest_session_hours?: number
          id?: boolean
          kick_minutes?: number
          message_edit_mode?: Database["public"]["Enums"]["chat_edit_mode"]
          message_edit_window_minutes?: number
          new_public_rooms_allow_guests?: boolean
          private_room_creation?: Database["public"]["Enums"]["chat_private_room_creation"]
          private_room_join?: Database["public"]["Enums"]["chat_private_room_join"]
          updated_at?: string
          updated_by?: string | null
        }
        Update: {
          dm_allow_nobody_option?: boolean
          dm_default_privacy?: Database["public"]["Enums"]["chat_dm_privacy"]
          guest_access_enabled?: boolean
          guest_session_hours?: number
          id?: boolean
          kick_minutes?: number
          message_edit_mode?: Database["public"]["Enums"]["chat_edit_mode"]
          message_edit_window_minutes?: number
          new_public_rooms_allow_guests?: boolean
          private_room_creation?: Database["public"]["Enums"]["chat_private_room_creation"]
          private_room_join?: Database["public"]["Enums"]["chat_private_room_join"]
          updated_at?: string
          updated_by?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "chat_settings_updated_by_fkey"
            columns: ["updated_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_settings_audit: {
        Row: {
          changed_at: string
          changed_by: string | null
          id: string
          new_value: Json | null
          old_value: Json | null
          setting: string
        }
        ComputedFields: never
        Insert: {
          changed_at?: string
          changed_by?: string | null
          id?: string
          new_value?: Json | null
          old_value?: Json | null
          setting: string
        }
        Update: {
          changed_at?: string
          changed_by?: string | null
          id?: string
          new_value?: Json | null
          old_value?: Json | null
          setting?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_settings_audit_changed_by_fkey"
            columns: ["changed_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_user_blocks: {
        Row: {
          blocked_id: string
          blocker_id: string
          created_at: string
        }
        ComputedFields: never
        Insert: {
          blocked_id: string
          blocker_id: string
          created_at?: string
        }
        Update: {
          blocked_id?: string
          blocker_id?: string
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_user_blocks_blocked_id_fkey"
            columns: ["blocked_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_user_blocks_blocker_id_fkey"
            columns: ["blocker_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_user_presence: {
        Row: {
          avatar_url: string | null
          display_name: string
          gender: string | null
          guest_session_id: string | null
          last_seen_at: string
          presence_key: string
          room_id: string | null
          status: string
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          avatar_url?: string | null
          display_name: string
          gender?: string | null
          guest_session_id?: string | null
          last_seen_at?: string
          presence_key: string
          room_id?: string | null
          status?: string
          user_id?: string | null
        }
        Update: {
          avatar_url?: string | null
          display_name?: string
          gender?: string | null
          guest_session_id?: string | null
          last_seen_at?: string
          presence_key?: string
          room_id?: string | null
          status?: string
          user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "chat_user_presence_guest_session_id_fkey"
            columns: ["guest_session_id"]
            isOneToOne: false
            referencedRelation: "chat_guest_sessions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_user_presence_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "chat_rooms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "chat_user_presence_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      chat_user_settings: {
        Row: {
          dm_privacy: Database["public"]["Enums"]["chat_dm_privacy"]
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          dm_privacy?: Database["public"]["Enums"]["chat_dm_privacy"]
          updated_at?: string
          user_id: string
        }
        Update: {
          dm_privacy?: Database["public"]["Enums"]["chat_dm_privacy"]
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "chat_user_settings_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          avatar_url: string | null
          bio: string | null
          created_at: string
          display_name: string
          gender: string | null
          id: string
          updated_at: string
          username: string | null
        }
        ComputedFields: never
        Insert: {
          avatar_url?: string | null
          bio?: string | null
          created_at?: string
          display_name: string
          gender?: string | null
          id: string
          updated_at?: string
          username?: string | null
        }
        Update: {
          avatar_url?: string | null
          bio?: string | null
          created_at?: string
          display_name?: string
          gender?: string | null
          id?: string
          updated_at?: string
          username?: string | null
        }
        Relationships: []
      }
      user_roles: {
        Row: {
          created_at: string
          id: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          role?: Database["public"]["Enums"]["app_role"]
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      chat_add_room_member: {
        Args: {
          _actor: string
          _role?: Database["public"]["Enums"]["chat_room_role"]
          _room_id: string
          _user_id: string
        }
        Returns: undefined
      }
      chat_admin_get_settings: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      chat_admin_list_settings_audit: {
        Args: { _limit?: number }
        Returns: {
          changed_at: string
          changed_by: string
          changed_by_name: string
          new_value: Json
          old_value: Json
          setting: string
        }[]
      }
      chat_admin_set_room_guest_access: {
        Args: { _allowed: boolean; _room_id: string }
        Returns: undefined
      }
      chat_admin_update_settings: { Args: { _changes: Json }; Returns: Json }
      chat_can_access_topic: { Args: { _topic: string }; Returns: boolean }
      chat_can_moderate_room: { Args: { _room_id: string }; Returns: boolean }
      chat_can_read_room: { Args: { _room_id: string }; Returns: boolean }
      chat_can_send_typing: { Args: { _topic: string }; Returns: boolean }
      chat_can_view_attachment: {
        Args: { _guest_id: string; _storage_path: string; _user_id: string }
        Returns: boolean
      }
      chat_cleanup: { Args: Record<PropertyKey, never>; Returns: undefined }
      chat_create_guest_session: {
        Args: {
          _gender: string
          _ip_hash: string
          _nickname: string
          _token_hash: string
        }
        Returns: {
          expires_at: string
          gender: string
          id: string
          nickname: string
        }[]
      }
      chat_create_room: {
        Args: {
          _actor: string
          _allow_guests: boolean
          _description: string
          _name: string
          _password?: string
          _slug: string
          _visibility: Database["public"]["Enums"]["chat_room_visibility"]
        }
        Returns: string
      }
      chat_delete_message: {
        Args: { _guest_id: string; _message_id: string; _user_id: string }
        Returns: undefined
      }
      chat_edit_message: {
        Args: {
          _body: string
          _guest_id: string
          _message_id: string
          _user_id: string
        }
        Returns: {
          body: string | null
          client_message_id: string
          conversation_id: string | null
          created_at: string
          deleted_at: string | null
          deleted_by: string | null
          edited_at: string | null
          id: string
          kind: string
          reply_to_id: string | null
          room_id: string | null
          sender_avatar_url: string | null
          sender_guest_id: string | null
          sender_name: string
          sender_user_id: string | null
          seq: number
        }
        SetofOptions: {
          from: "*"
          to: "chat_messages"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      chat_get_client_settings: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      chat_heartbeat: {
        Args: {
          _guest_id: string
          _room_id: string
          _status?: string
          _user_id: string
        }
        Returns: undefined
      }
      chat_is_conversation_member: {
        Args: { _conversation_id: string }
        Returns: boolean
      }
      chat_is_staff: { Args: Record<PropertyKey, never>; Returns: boolean }
      chat_join_room: {
        Args: { _password?: string; _room_id: string; _user_id: string }
        Returns: string
      }
      chat_leave_room: {
        Args: { _room_id: string; _user_id: string }
        Returns: undefined
      }
      chat_list_messages: {
        Args: {
          _after_seq?: number
          _before_seq?: number
          _conversation_id: string
          _guest_id: string
          _limit?: number
          _room_id: string
          _user_id: string
        }
        Returns: {
          body: string | null
          client_message_id: string
          conversation_id: string | null
          created_at: string
          deleted_at: string | null
          deleted_by: string | null
          edited_at: string | null
          id: string
          kind: string
          reply_to_id: string | null
          room_id: string | null
          sender_avatar_url: string | null
          sender_guest_id: string | null
          sender_name: string
          sender_user_id: string | null
          seq: number
        }[]
        SetofOptions: {
          from: "*"
          to: "chat_messages"
          isOneToOne: false
          isSetofReturn: true
        }
      }
      chat_list_presence: {
        Args: { _guest_id: string; _room_id: string; _user_id: string }
        Returns: {
          avatar_url: string
          display_name: string
          gender: string
          is_guest: boolean
          last_seen_at: string
          presence_key: string
          status: string
          user_id: string
        }[]
      }
      chat_mark_read: {
        Args: {
          _conversation_id: string
          _room_id: string
          _seq: number
          _user_id: string
        }
        Returns: undefined
      }
      chat_moderate: {
        Args: {
          _action: Database["public"]["Enums"]["chat_mod_action"]
          _actor: string
          _duration?: string
          _message_id: string
          _reason?: string
          _room_id: string
          _target_guest: string
          _target_user: string
        }
        Returns: string
      }
      chat_open_dm: {
        Args: { _from: string; _to: string }
        Returns: {
          can_send: boolean
          conversation_id: string
          reason: string
        }[]
      }
      chat_report: {
        Args: {
          _message_id: string
          _reason: string
          _reporter: string
          _target_guest: string
          _target_user: string
        }
        Returns: string
      }
      chat_resolve_guest_session: {
        Args: { _token_hash: string }
        Returns: {
          expires_at: string
          gender: string
          id: string
          nickname: string
        }[]
      }
      chat_resolve_report: {
        Args: {
          _actor: string
          _report_id: string
          _status: Database["public"]["Enums"]["chat_report_status"]
        }
        Returns: undefined
      }
      chat_revoke_guest_session: {
        Args: { _token_hash: string }
        Returns: undefined
      }
      chat_send_message: {
        Args: {
          _attachments?: Json
          _body: string
          _client_message_id: string
          _conversation_id: string
          _guest_id: string
          _reply_to_id?: string
          _room_id: string
          _user_id: string
        }
        Returns: {
          body: string | null
          client_message_id: string
          conversation_id: string | null
          created_at: string
          deleted_at: string | null
          deleted_by: string | null
          edited_at: string | null
          id: string
          kind: string
          reply_to_id: string | null
          room_id: string | null
          sender_avatar_url: string | null
          sender_guest_id: string | null
          sender_name: string
          sender_user_id: string | null
          seq: number
        }
        SetofOptions: {
          from: "*"
          to: "chat_messages"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      chat_set_block: {
        Args: { _blocked: boolean; _target: string; _user_id: string }
        Returns: undefined
      }
      chat_set_dm_privacy: {
        Args: {
          _user_id: string
          _value: Database["public"]["Enums"]["chat_dm_privacy"]
        }
        Returns: undefined
      }
      chat_toggle_reaction: {
        Args: { _emoji: string; _message_id: string; _user_id: string }
        Returns: boolean
      }
      current_user_has_role: {
        Args: { _role: Database["public"]["Enums"]["app_role"] }
        Returns: boolean
      }
    }
    Enums: {
      app_role: "admin" | "moderator" | "user"
      chat_dm_privacy: "everyone" | "nobody"
      chat_edit_mode: "anytime" | "within_window" | "disabled"
      chat_mod_action:
        | "mute"
        | "unmute"
        | "kick"
        | "ban"
        | "unban"
        | "delete_message"
        | "warn"
      chat_private_room_creation: "registered" | "staff_only"
      chat_private_room_join: "password_or_invite" | "invite_only"
      chat_report_status: "open" | "reviewing" | "resolved" | "dismissed"
      chat_restriction: "mute" | "ban"
      chat_room_role: "owner" | "moderator" | "member"
      chat_room_visibility: "public" | "private"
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
    Enums: {
      app_role: ["admin", "moderator", "user"],
      chat_dm_privacy: ["everyone", "nobody"],
      chat_edit_mode: ["anytime", "within_window", "disabled"],
      chat_mod_action: [
        "mute",
        "unmute",
        "kick",
        "ban",
        "unban",
        "delete_message",
        "warn",
      ],
      chat_private_room_creation: ["registered", "staff_only"],
      chat_private_room_join: ["password_or_invite", "invite_only"],
      chat_report_status: ["open", "reviewing", "resolved", "dismissed"],
      chat_restriction: ["mute", "ban"],
      chat_room_role: ["owner", "moderator", "member"],
      chat_room_visibility: ["public", "private"],
    },
  },
} as const
