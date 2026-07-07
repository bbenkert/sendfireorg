defmodule Sendfire.Repo.Migrations.CreateDomainTables do
  use Ecto.Migration

  def change do
    create table(:missionary_profiles) do
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:organization_id, references(:organizations, on_delete: :nilify_all))
      add(:bio, :text)
      add(:ministry_focus, :string)
      add(:country, :string)
      add(:city, :string)
      add(:giving_links, :text)
      add(:website_url, :string)
      add(:social_media_links, :string)
      add(:started_ministry_at, :date)
      add(:ministry_description, :text)
      add(:accepting_messages, :boolean, null: false, default: true)
      add(:slug, :string)
      add(:sensitive_flag, :boolean, null: false, default: false)
      add(:public_profile_level, :integer, null: false, default: 0)
      add(:pseudonym, :string)
      add(:public_region, :string)
      add(:safety_options, :map, null: false, default: %{})
      # 0=public, 1=limited, 2=private
      add(:safety_mode, :integer, null: false, default: 0)
      # none, pending, verified, rejected
      add(:organization_verification_status, :string, null: false, default: "none")
      add(:organization_verified_at, :utc_datetime)
      add(:organization_verifier_id, references(:users, on_delete: :nilify_all))

      timestamps(type: :utc_datetime)
    end

    create(unique_index(:missionary_profiles, [:user_id]))
    create(unique_index(:missionary_profiles, [:slug]))
    create(index(:missionary_profiles, [:ministry_focus]))
    create(index(:missionary_profiles, [:country]))
    create(index(:missionary_profiles, [:sensitive_flag]))
    create(index(:missionary_profiles, [:public_profile_level]))
    create(index(:missionary_profiles, [:safety_mode]))
    create(index(:missionary_profiles, [:organization_verification_status]))

    create table(:prayer_requests) do
      add(:missionary_profile_id, references(:missionary_profiles, on_delete: :delete_all),
        null: false
      )

      add(:title, :string, null: false)
      add(:body, :text)
      add(:tags, :map)
      # 0=open, 1=answered, 2=closed
      add(:status, :integer, null: false, default: 0)
      # 0=low, 1=medium, 2=high
      add(:urgency, :integer, null: false, default: 0)
      add(:published_at, :utc_datetime)
      # public, followers, private
      add(:visibility, :string, null: false, default: "public")
      add(:answered, :boolean, null: false, default: false)
      add(:answered_at, :utc_datetime)

      timestamps(type: :utc_datetime)
    end

    create(index(:prayer_requests, [:missionary_profile_id]))
    create(index(:prayer_requests, [:title]))
    create(index(:prayer_requests, [:status]))
    create(index(:prayer_requests, [:urgency]))
    create(index(:prayer_requests, [:published_at]))
    create(index(:prayer_requests, [:visibility]))
    create(index(:prayer_requests, [:answered]))

    create table(:prayer_actions) do
      add(:prayer_request_id, references(:prayer_requests, on_delete: :delete_all), null: false)
      add(:user_id, references(:users, on_delete: :delete_all), null: false)

      timestamps(type: :utc_datetime)
    end

    create(unique_index(:prayer_actions, [:prayer_request_id, :user_id]))
    create(index(:prayer_actions, [:user_id]))
    create(index(:prayer_actions, [:inserted_at]))

    create table(:missionary_updates) do
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:title, :string, null: false)
      # 0=general, 1=urgent, 2=prayer
      add(:update_type, :integer, null: false, default: 0)
      # 0=draft, 1=published, 2=archived
      add(:status, :integer, null: false, default: 0)
      add(:is_urgent, :boolean, null: false, default: false)
      add(:tags, :string)
      add(:published_at, :utc_datetime)
      # 0=public, 1=followers, 2=private
      add(:visibility, :integer, null: false, default: 0)
      add(:content, :text)

      timestamps(type: :utc_datetime)
    end

    create(index(:missionary_updates, [:user_id]))
    create(index(:missionary_updates, [:title]))
    create(index(:missionary_updates, [:update_type]))
    create(index(:missionary_updates, [:status]))
    create(index(:missionary_updates, [:is_urgent]))
    create(index(:missionary_updates, [:published_at]))
    create(index(:missionary_updates, [:visibility]))

    create table(:follows) do
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:followable_type, :string, null: false)
      add(:followable_id, :integer, null: false)
      add(:notifications_enabled, :boolean, null: false, default: true)

      timestamps(type: :utc_datetime)
    end

    create(
      unique_index(:follows, [:user_id, :followable_type, :followable_id],
        name: :unique_user_followable
      )
    )

    create(index(:follows, [:followable_type, :followable_id]))

    create table(:conversations) do
      add(:sender_id, references(:users, on_delete: :delete_all), null: false)
      add(:recipient_id, references(:users, on_delete: :delete_all), null: false)
      add(:is_blocked, :boolean, null: false, default: false)
      add(:blocked_at, :utc_datetime)

      timestamps(type: :utc_datetime)
    end

    create(unique_index(:conversations, [:sender_id, :recipient_id]))
    create(index(:conversations, [:is_blocked]))
    create(index(:conversations, [:updated_at]))

    create table(:messages) do
      add(:conversation_id, references(:conversations, on_delete: :delete_all))
      add(:sender_id, references(:users, on_delete: :delete_all), null: false)
      add(:recipient_id, references(:users, on_delete: :delete_all), null: false)
      add(:subject, :string, null: false)
      add(:content, :text)
      add(:type, :string, null: false, default: "direct")
      add(:status, :string, null: false, default: "sent")
      add(:is_read, :boolean, null: false, default: false)
      add(:is_starred, :boolean, null: false, default: false)
      add(:is_archived, :boolean, null: false, default: false)
      add(:read_at, :utc_datetime)
      add(:replied_at, :utc_datetime)
      add(:parent_id, references(:messages, on_delete: :delete_all))
      add(:thread_id, :string)
      add(:metadata, :map)
      add(:deleted_at, :utc_datetime)

      timestamps(type: :utc_datetime)
    end

    create(index(:messages, [:conversation_id]))
    create(index(:messages, [:sender_id]))
    create(index(:messages, [:recipient_id]))
    create(index(:messages, [:read_at]))
    create(index(:messages, [:inserted_at]))
    create(index(:messages, [:type]))
    create(index(:messages, [:status]))
    create(index(:messages, [:is_read]))
    create(index(:messages, [:is_starred]))
    create(index(:messages, [:is_archived]))
    create(index(:messages, [:thread_id]))

    create table(:notifications) do
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:notification_type, :string, null: false)
      add(:payload, :map, null: false, default: %{})
      add(:read_at, :utc_datetime)

      timestamps(type: :utc_datetime)
    end

    create(index(:notifications, [:notification_type]))
    create(index(:notifications, [:read_at]))
    create(index(:notifications, [:user_id, :read_at]))

    create table(:email_logs) do
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:email_type, :string, null: false)
      add(:resend_id, :string, null: false)
      add(:sent_at, :utc_datetime)
      add(:bounced_at, :utc_datetime)
      add(:complained_at, :utc_datetime)
      add(:delivered_at, :utc_datetime)
      add(:meta, :map, null: false, default: %{})

      timestamps(type: :utc_datetime)
    end

    create(index(:email_logs, [:user_id]))
    create(index(:email_logs, [:email_type]))
    create(unique_index(:email_logs, [:resend_id]))
    create(index(:email_logs, [:sent_at]))
    create(index(:email_logs, [:bounced_at]))
    create(index(:email_logs, [:complained_at]))
  end
end
