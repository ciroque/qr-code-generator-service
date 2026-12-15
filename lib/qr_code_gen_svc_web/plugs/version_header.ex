defmodule QrCodeGenSvcWeb.Plugs.VersionHeader do
  @moduledoc """
  Adds `x-app-version` to every response, so raw image responses and
  errors also say which version produced them.
  """

  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts), do: put_resp_header(conn, "x-app-version", QrCodeGenSvc.version())
end
