defmodule GenieosWeb.PageController do
  use GenieosWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end

  def redirect_home(conn, _params) do
    redirect(conn, to: ~p"/")
  end
end
