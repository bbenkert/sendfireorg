defmodule Sendfire.Repo.Migrations.CreateUsersAuthTables do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :name, :string, null: false
      add :email, :string, null: false, collate: :nocase
      add :hashed_password, :string
      add :confirmed_at, :utc_datetime
      # 0=supporter, 1=missionary, 2=admin, 3=organization_admin
      add :role, :integer, null: false, default: 0
      # 0=pending, 1=approved, 2=flagged, 3=suspended
      add :status, :integer, null: false, default: 0
      add :is_active, :boolean, null: false, default: true
      add :current_sign_in_ip, :string
      add :current_sign_in_at, :utc_datetime
      add :sign_in_count, :integer, null: false, default: 0
      add :organization_id, references(:organizations, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:email])
    create index(:users, [:role])
    create index(:users, [:status])
    create index(:users, [:organization_id])

    create table(:users_tokens) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :token, :binary, null: false, size: 32
      add :context, :string, null: false
      add :sent_to, :string
      add :authenticated_at, :utc_datetime

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:users_tokens, [:user_id])
    create unique_index(:users_tokens, [:context, :token])
  end
end
