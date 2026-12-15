defmodule QrCodeGenSvcWeb.PageController do
  @moduledoc """
  Serves the QR code form at `/`: a static page in `priv/static` whose
  script calls the API. Its security headers come from the router's
  `:page` pipeline.
  """

  use QrCodeGenSvcWeb, :controller

  def index(conn, _params) do
    conn
    |> put_resp_content_type("text/html")
    |> send_file(200, Application.app_dir(:qr_code_gen_svc, "priv/static/index.html"))
  end
end
