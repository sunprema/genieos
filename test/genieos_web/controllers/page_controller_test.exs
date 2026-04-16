defmodule GenieosWeb.PageControllerTest do
  use GenieosWeb.ConnCase

  test "GET / renders overview dashboard", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Decision registry"
  end
end
