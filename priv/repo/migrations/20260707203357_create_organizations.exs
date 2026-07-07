defmodule Sendfire.Repo.Migrations.CreateOrganizations do
  use Ecto.Migration

  def change do
    create table(:organizations) do
      add(:name, :string, null: false)
      add(:slug, :string, null: false)
      add(:settings, :map, null: false, default: %{})
      add(:contact_email, :string)
      add(:description, :text)
      # approved, pending, rejected
      add(:status, :string, null: false, default: "approved")
      add(:requested_by_user_id, references(:users, on_delete: :nilify_all))
      add(:preferred_manager_user_id, references(:users, on_delete: :nilify_all))
      add(:manager_user_id, references(:users, on_delete: :nilify_all))
      add(:approved_by_user_id, references(:users, on_delete: :nilify_all))
      add(:approved_at, :utc_datetime)
      add(:rejected_by_user_id, references(:users, on_delete: :nilify_all))
      add(:rejected_at, :utc_datetime)
      add(:rejection_reason, :text)

      timestamps(type: :utc_datetime)
    end

    create(index(:organizations, [:name]))
    create(unique_index(:organizations, [:slug]))
    create(index(:organizations, [:status]))
  end
end
