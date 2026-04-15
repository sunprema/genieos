defmodule Genieos.Decisions.ADRTest do
  use Genieos.DataCase, async: true

  import Genieos.Test.Factories

  @senior %{id: "agent-senior", role: :senior_architect}
  @devops %{id: "agent-devops", role: :devops}
  @junior %{id: "agent-junior", role: :junior_patcher}

  # ── create ────────────────────────────────────────────────────────────────

  describe "create_adr/2" do
    test "creates an ADR with valid attributes" do
      assert {:ok, adr} = Genieos.Decisions.create_adr(valid_adr_attrs(), actor: @senior)
      assert adr.title == "Use Ash for all data access"
      assert adr.status == :proposed
      assert adr.locked == false
    end

    test "defaults status to :proposed" do
      assert {:ok, adr} = Genieos.Decisions.create_adr(valid_adr_attrs(), actor: @senior)
      assert adr.status == :proposed
    end

    test "any role can create an ADR" do
      assert {:ok, _adr} = Genieos.Decisions.create_adr(valid_adr_attrs(), actor: @junior)
    end

    test "returns error when required fields are missing" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Decisions.create_adr(%{author: "test"}, actor: @senior)
    end
  end

  # ── read / list ───────────────────────────────────────────────────────────

  describe "list_adrs/1 and get_adr/2" do
    test "lists all ADRs" do
      seed_proposed_adr!("ADR One")
      seed_proposed_adr!("ADR Two")

      assert {:ok, adrs} = Genieos.Decisions.list_adrs(actor: @senior)
      titles = Enum.map(adrs, & &1.title)
      assert "ADR One" in titles
      assert "ADR Two" in titles
    end

    test "get_adr returns a specific ADR by id" do
      adr = seed_proposed_adr!("Specific ADR")
      assert {:ok, found} = Genieos.Decisions.get_adr(adr.id, actor: @senior)
      assert found.id == adr.id
    end

    test "get_adr returns error for unknown id" do
      assert {:error, _} =
               Genieos.Decisions.get_adr(Ash.UUID.generate(), actor: @senior)
    end
  end

  # ── update ────────────────────────────────────────────────────────────────

  describe "update_adr/3" do
    test "updates an unlocked ADR" do
      adr = seed_proposed_adr!("Original Title")

      assert {:ok, updated} =
               Genieos.Decisions.update_adr(adr, %{title: "Updated Title"}, actor: @senior)

      assert updated.title == "Updated Title"
    end

    test "cannot update a locked ADR" do
      locked = seed_locked_adr!("Locked ADR")

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Decisions.update_adr(locked, %{title: "Changed"}, actor: @senior)
    end
  end

  # ── destroy (soft-delete) ─────────────────────────────────────────────────

  describe "destroy_adr/2" do
    test "soft-deletes by setting status to :deprecated" do
      adr = seed_proposed_adr!("Deletable ADR")
      assert {:ok, deleted} = Genieos.Decisions.destroy_adr(adr, actor: @senior)
      assert deleted.status == :deprecated
    end

    test "cannot soft-delete a locked ADR" do
      locked = seed_locked_adr!("Locked ADR")

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Decisions.destroy_adr(locked, actor: @senior)
    end
  end

  # ── accept ────────────────────────────────────────────────────────────────

  describe "accept_adr/2" do
    test "senior architect can accept a proposed ADR" do
      adr = seed_proposed_adr!("Ash data access")
      assert {:ok, accepted} = Genieos.Decisions.accept_adr(adr, actor: @senior)
      assert accepted.status == :accepted
    end

    test "devops can accept a proposed ADR" do
      adr = seed_proposed_adr!("Ash data access")
      assert {:ok, accepted} = Genieos.Decisions.accept_adr(adr, actor: @devops)
      assert accepted.status == :accepted
    end

    test "junior patcher cannot accept an ADR" do
      adr = seed_proposed_adr!("Ash data access")

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Decisions.accept_adr(adr, actor: @junior)
    end

    test "cannot accept an already-accepted ADR" do
      adr = seed_accepted_adr!("Already Accepted")

      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Decisions.accept_adr(adr, actor: @senior)
    end

    test "cannot accept a deprecated ADR" do
      adr = seed_proposed_adr!("Deprecated ADR")
      {:ok, deprecated} = Genieos.Decisions.destroy_adr(adr, actor: @senior)

      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Decisions.accept_adr(deprecated, actor: @senior)
    end
  end

  # ── supersede ─────────────────────────────────────────────────────────────

  describe "supersede_adr/3" do
    test "senior architect can supersede an accepted ADR" do
      old_adr = seed_accepted_adr!("Old Policy")
      new_adr = seed_accepted_adr!("New Policy")

      assert {:ok, superseded} =
               Genieos.Decisions.supersede_adr(old_adr, new_adr.id, actor: @senior)

      assert superseded.status == :superseded
      assert superseded.superseded_by == new_adr.id
    end

    test "junior patcher cannot supersede an ADR" do
      old_adr = seed_accepted_adr!("Old Policy")
      new_adr = seed_accepted_adr!("New Policy")

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Decisions.supersede_adr(old_adr, new_adr.id, actor: @junior)
    end

    test "cannot supersede a proposed ADR" do
      proposed = seed_proposed_adr!("Not Yet Accepted")
      replacement = seed_accepted_adr!("Replacement")

      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Decisions.supersede_adr(proposed, replacement.id, actor: @senior)
    end
  end
end
