defmodule Sendfire.MessagingTest do
  use Sendfire.DataCase, async: false

  import Sendfire.AccountsFixtures

  alias Sendfire.Messaging

  setup do
    supporter = supporter_fixture()
    missionary = missionary_fixture()
    profile = missionary_profile_fixture(missionary, %{accepting_messages: true, safety_mode: 0})

    %{supporter: supporter, missionary: missionary, profile: profile}
  end

  describe "can_send_message?/2" do
    test "supporter can message an accepting public missionary", %{
      supporter: supporter,
      missionary: missionary
    } do
      assert Messaging.can_send_message?(supporter, missionary)
    end

    test "cannot message a missionary who is not accepting messages", %{
      supporter: supporter,
      missionary: missionary,
      profile: profile
    } do
      profile |> Ecto.Changeset.change(accepting_messages: false) |> Repo.update!()
      refute Messaging.can_send_message?(supporter, missionary)
    end

    test "cannot message yourself", %{supporter: supporter} do
      refute Messaging.can_send_message?(supporter, supporter)
    end

    test "admins can always send", %{missionary: missionary} do
      admin = admin_fixture()
      assert Messaging.can_send_message?(admin, missionary)
    end
  end

  describe "send_message/3 and replies" do
    test "creates a message with a thread id", %{supporter: supporter, missionary: missionary} do
      {:ok, message} =
        Messaging.send_message(supporter, missionary, %{
          "subject" => "Hello",
          "content" => "Praying for you!",
          "type" => "encouragement"
        })

      assert message.thread_id
      assert message.status == "sent"
      refute message.is_read
    end

    test "reply inherits thread and prefixes subject", %{
      supporter: supporter,
      missionary: missionary
    } do
      {:ok, message} =
        Messaging.send_message(supporter, missionary, %{
          "subject" => "Hello",
          "content" => "Praying for you!"
        })

      {:ok, reply} = Messaging.reply_to_message(message, missionary, "Thank you!")

      assert reply.subject == "Re: Hello"
      assert reply.thread_id == message.thread_id
      assert reply.parent_id == message.id
      assert reply.recipient_id == supporter.id
    end
  end

  describe "mailbox" do
    test "inbox/sent/unread filters and counts", %{supporter: supporter, missionary: missionary} do
      {:ok, m1} =
        Messaging.send_message(supporter, missionary, %{
          "subject" => "First",
          "content" => "Hi"
        })

      {:ok, _m2} =
        Messaging.send_message(supporter, missionary, %{
          "subject" => "Second",
          "content" => "Hi again"
        })

      assert %{total: 2} = Messaging.list_messages(missionary, %{"filter" => "inbox"})
      assert %{total: 2} = Messaging.list_messages(supporter, %{"filter" => "sent"})
      assert Messaging.unread_count(missionary) == 2

      {:ok, _} = Messaging.mark_as_read(m1)
      assert Messaging.unread_count(missionary) == 1

      Messaging.mark_all_read(missionary)
      assert Messaging.unread_count(missionary) == 0
    end

    test "star and archive toggles", %{supporter: supporter, missionary: missionary} do
      {:ok, message} =
        Messaging.send_message(supporter, missionary, %{"subject" => "S", "content" => "C"})

      {:ok, message} = Messaging.toggle_star(message)
      assert message.is_starred

      {:ok, message} = Messaging.toggle_archive(message)
      assert message.is_archived
      assert message.status == "archived"

      assert %{total: 0} = Messaging.list_messages(missionary, %{"filter" => "inbox"})
      assert %{total: 1} = Messaging.list_messages(missionary, %{"filter" => "archived"})
    end

    test "soft-deleted messages disappear from listings", %{
      supporter: supporter,
      missionary: missionary
    } do
      {:ok, message} =
        Messaging.send_message(supporter, missionary, %{"subject" => "S", "content" => "C"})

      {:ok, _} = Messaging.delete_message(message)

      assert %{total: 0} = Messaging.list_messages(missionary, %{"filter" => "inbox"})
    end
  end
end
