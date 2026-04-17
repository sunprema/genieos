defmodule GenieosWeb.PageControllerTest do
  use GenieosWeb.ConnCase

  test "GET / renders landing page", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "genieos"
  end
end
