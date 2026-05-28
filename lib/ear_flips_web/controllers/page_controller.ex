defmodule EarFlipsWeb.PageController do
  use EarFlipsWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
