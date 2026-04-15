defmodule GenieosWeb.PageController do
  use GenieosWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
