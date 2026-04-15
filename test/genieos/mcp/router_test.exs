defmodule Genieos.MCP.RouterTest do
  use Genieos.DataCase, async: true

  import Genieos.Test.Factories

  @agent %{id: "test-agent", role: :junior_patcher}

  test "dispatches known methods to handler" do
    # list_skills is safe and always works without setup
    assert {:ok, %{skills: _, count: _}} =
             Genieos.MCP.Router.dispatch(
               %{"jsonrpc" => "2.0", "method" => "genieos/list_skills", "params" => %{}},
               @agent
             )
  end

  test "returns -32601 for unknown method" do
    assert {:error, -32_601, msg} =
             Genieos.MCP.Router.dispatch(
               %{"jsonrpc" => "2.0", "method" => "genieos/unknown", "params" => %{}},
               @agent
             )

    assert msg =~ "not found"
  end

  test "returns -32600 for missing method field" do
    assert {:error, -32_600, _} =
             Genieos.MCP.Router.dispatch(%{"jsonrpc" => "2.0"}, @agent)
  end

  test "nil params defaults to empty map" do
    assert {:ok, _} =
             Genieos.MCP.Router.dispatch(
               %{"jsonrpc" => "2.0", "method" => "genieos/list_skills"},
               @agent
             )
  end
end
