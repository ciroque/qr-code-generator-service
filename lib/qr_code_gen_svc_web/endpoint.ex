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

  # Bodies are capped to fit the largest request: a logo of up to 64 KiB
  # as base64 (QrCodeGenSvc.Render.Logo.max_bytes/0), the data (see
  # QrCodeGenSvc.Generator.max_bytes/1) and room for JSON escaping. Larger
  # ones get a 413 before they are read in full. No multipart: the logo
  # comes as base64 in the JSON.
  plug Plug.Parsers,
    parsers: [:urlencoded, :json],
    pass: ["*/*"],
    length: 98_304,
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug QrCodeGenSvcWeb.Router
end
