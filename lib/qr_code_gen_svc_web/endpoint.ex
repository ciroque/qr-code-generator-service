defmodule QrCodeGenSvcWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :qr_code_gen_svc

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :qr_code_gen_svc,
    gzip: false,
    only: QrCodeGenSvcWeb.static_paths(),
    headers: %{"x-content-type-options" => "nosniff"}

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    plug Phoenix.CodeReloader
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  # Bodies are capped well above the QR capacity (see
  # QrCodeGenSvc.Generator.max_bytes/0) to leave room for JSON escaping;
  # larger ones get a 413 before they are read in full. No multipart: the
  # API takes no file uploads.
  plug Plug.Parsers,
    parsers: [:urlencoded, :json],
    pass: ["*/*"],
    length: 16_384,
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug QrCodeGenSvcWeb.Router
end
