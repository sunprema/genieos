defmodule GenieosWeb.PageController do
  use GenieosWeb, :controller

  def home(conn, _params) do
    conn
    |> put_root_layout(html: {GenieosWeb.Layouts, :landing})
    |> put_layout(html: false)
    |> render(:home)
  end

  def redirect_home(conn, _params) do
    redirect(conn, to: ~p"/dashboard")
  end
end
