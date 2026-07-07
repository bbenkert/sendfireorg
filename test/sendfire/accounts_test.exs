defmodule Sendfire.AccountsTest do
  use Sendfire.DataCase, async: false

  import Sendfire.AccountsFixtures

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User

  describe "register_user/1" do
    test "registers a supporter with pending status" do
      email = unique_user_email()

      {:ok, user} =
        Accounts.register_user(%{
          "name" => "New Supporter",
          "email" => email,
          "password" => "password",
          "password_confirmation" => "password",
          "role" => 0
        })

      assert user.email == email
      assert User.supporter?(user)
      assert User.pending?(user)
      assert user.confirmed_at == nil
      assert is_binary(user.hashed_password)
    end

    test "requires name, email and password" do
      {:error, changeset} = Accounts.register_user(%{})

      assert %{name: ["can't be blank"], email: ["can't be blank"], password: ["can't be blank"]} =
               errors_on(changeset)
    end

    test "enforces minimum password length of 8" do
      {:error, changeset} =
        Accounts.register_user(
          valid_user_attributes(%{"password" => "short", "password_confirmation" => "short"})
        )

      assert "should be at least 8 character(s)" in errors_on(changeset).password
    end

    test "requires password confirmation to match" do
      {:error, changeset} =
        Accounts.register_user(
          valid_user_attributes(%{"password_confirmation" => "different-password"})
        )

      assert "does not match password" in errors_on(changeset).password_confirmation
    end

    test "rejects duplicate emails" do
      user = user_fixture()

      {:error, changeset} =
        Accounts.register_user(valid_user_attributes(%{"email" => user.email}))

      assert "has already been taken" in errors_on(changeset).email
    end

    test "only allows supporter or missionary roles" do
      {:error, changeset} = Accounts.register_user(valid_user_attributes(%{"role" => 2}))
      assert "is invalid" in errors_on(changeset).role
    end
  end

  describe "confirm_user!/1" do
    test "verifying a supporter approves them (Laravel listener behavior)" do
      user = unconfirmed_user_fixture(%{"role" => 0})
      assert User.pending?(user)

      {:ok, user} = Accounts.confirm_user!(user)

      assert user.confirmed_at
      assert User.approved?(user)
    end

    test "verifying a missionary keeps them pending (needs admin approval)" do
      user = unconfirmed_user_fixture(%{"role" => 1})

      {:ok, user} = Accounts.confirm_user!(user)

      assert user.confirmed_at
      assert User.pending?(user)
    end
  end

  describe "get_user_by_email_and_password/2" do
    test "returns the user with valid credentials" do
      user = user_fixture()
      assert %User{} = Accounts.get_user_by_email_and_password(user.email, valid_user_password())
    end

    test "returns nil with invalid password" do
      user = user_fixture()
      refute Accounts.get_user_by_email_and_password(user.email, "wrong-password")
    end
  end

  describe "password reset" do
    test "delivers reset instructions and resets the password" do
      user = user_fixture()

      token =
        extract_user_token(fn url ->
          Accounts.deliver_user_reset_password_instructions(user, url)
        end)

      assert reset_user = Accounts.get_user_by_reset_password_token(token)
      assert reset_user.id == user.id

      {:ok, _user} =
        Accounts.reset_user_password(reset_user, %{
          "password" => "new-password-123",
          "password_confirmation" => "new-password-123"
        })

      assert Accounts.get_user_by_email_and_password(user.email, "new-password-123")
      refute Accounts.get_user_by_reset_password_token(token)
    end
  end

  describe "update_user_profile/2" do
    test "changing email resets verification" do
      user = user_fixture()
      assert user.confirmed_at

      {:ok, updated} =
        Accounts.update_user_profile(user, %{"name" => user.name, "email" => unique_user_email()})

      assert updated.confirmed_at == nil
    end

    test "keeping the same email keeps verification" do
      user = user_fixture()

      {:ok, updated} =
        Accounts.update_user_profile(user, %{"name" => "New Name", "email" => user.email})

      assert updated.confirmed_at
      assert updated.name == "New Name"
    end
  end

  describe "organizations" do
    test "request_organization creates a pending organization with slug" do
      user = user_fixture()

      {:ok, org} =
        Accounts.request_organization(%{
          "name" => "New Mission Org",
          "requested_by_user_id" => user.id
        })

      assert org.status == "pending"
      assert org.slug == "new-mission-org"
    end

    test "approve_organization marks approved and assigns manager" do
      admin = admin_fixture()
      user = user_fixture()

      {:ok, org} =
        Accounts.request_organization(%{
          "name" => "Approve Me",
          "requested_by_user_id" => user.id,
          "preferred_manager_user_id" => user.id
        })

      {:ok, org} = Accounts.approve_organization(org, admin)

      assert org.status == "approved"
      assert org.approved_by_user_id == admin.id
      assert org.manager_user_id == user.id
      assert org.approved_at
    end

    test "reject_organization records reason and rejecter" do
      admin = admin_fixture()

      {:ok, org} = Accounts.request_organization(%{"name" => "Reject Me"})
      {:ok, org} = Accounts.reject_organization(org, admin, "Not a real organization")

      assert org.status == "rejected"
      assert org.rejection_reason == "Not a real organization"
      assert org.rejected_by_user_id == admin.id
    end
  end
end
