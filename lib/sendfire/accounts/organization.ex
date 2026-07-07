defmodule Sendfire.Accounts.Organization do
  use Ecto.Schema
  import Ecto.Changeset

  schema "organizations" do
    field(:name, :string)
    field(:slug, :string)
    field(:settings, :map, default: %{})
    field(:contact_email, :string)
    field(:description, :string)
    field(:status, :string, default: "approved")
    field(:approved_at, :utc_datetime)
    field(:rejected_at, :utc_datetime)
    field(:rejection_reason, :string)

    belongs_to(:requested_by, Sendfire.Accounts.User, foreign_key: :requested_by_user_id)

    belongs_to(:preferred_manager, Sendfire.Accounts.User,
      foreign_key: :preferred_manager_user_id
    )

    belongs_to(:manager, Sendfire.Accounts.User, foreign_key: :manager_user_id)
    belongs_to(:approved_by, Sendfire.Accounts.User, foreign_key: :approved_by_user_id)
    belongs_to(:rejected_by, Sendfire.Accounts.User, foreign_key: :rejected_by_user_id)

    has_many(:users, Sendfire.Accounts.User)
    has_many(:missionary_profiles, Sendfire.Missions.MissionaryProfile)

    timestamps(type: :utc_datetime)
  end

  def changeset(organization, attrs) do
    organization
    |> cast(attrs, [:name, :slug, :contact_email, :description, :status])
    |> validate_required([:name])
    |> validate_length(:name, max: 255)
    |> validate_inclusion(:status, ["pending", "approved", "rejected"])
    |> maybe_put_slug()
    |> unique_constraint(:slug)
  end

  def request_changeset(organization, attrs) do
    organization
    |> cast(attrs, [
      :name,
      :contact_email,
      :description,
      :requested_by_user_id,
      :preferred_manager_user_id
    ])
    |> validate_required([:name])
    |> validate_length(:name, max: 255)
    |> put_change(:status, "pending")
    |> maybe_put_slug()
    |> unique_constraint(:slug)
  end

  defp maybe_put_slug(changeset) do
    case {get_field(changeset, :slug), get_change(changeset, :name)} do
      {nil, name} when is_binary(name) -> put_change(changeset, :slug, slugify(name))
      _ -> changeset
    end
  end

  def slugify(name) do
    name
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  def pending?(%__MODULE__{status: "pending"}), do: true
  def pending?(_), do: false

  def approved?(%__MODULE__{status: "approved"}), do: true
  def approved?(_), do: false
end
