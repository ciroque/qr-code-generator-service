defmodule QrCodeGenSvcWeb.Router do
  use QrCodeGenSvcWeb, :router

  pipeline :api do
    # json first: it is what */* and a missing Accept header get.
    plug :accepts, ["json", "png", "svg"]
    plug QrCodeGenSvcWeb.Plugs.VersionHeader
  end

  # The form's page. Its script and styles are files under /assets, and its
  # fonts and images under /fonts and /images, so the policy allows no
  # inline code; the generated image is shown from a blob: URL.
  @content_security_policy Enum.join(
                             [
                               "default-src 'none'",
                               "script-src 'self'",
                               "style-src 'self'",
                               "font-src 'self'",
                               "img-src 'self' blob:",
                               "connect-src 'self'",
                               "form-action 'self'",
                               "base-uri 'none'",
                               "frame-ancestors 'none'"
                             ],
                             "; "
                           )

  pipeline :page do
    plug :put_secure_browser_headers, %{
      "content-security-policy" => @content_security_policy,
      "referrer-policy" => "no-referrer"
    }
  end

  scope "/", QrCodeGenSvcWeb do
    pipe_through :page

    get "/", PageController, :index
  end

  scope "/api", QrCodeGenSvcWeb do
    pipe_through :api

    get "/qr-code", QrCodeController, :index
    post "/qr-code", QrCodeController, :create

    scope "/probez", Probez do
      get "/readyz", ReadinessController, :index
      get "/livez", LivenessController, :index
      get "/startz", StartupController, :index
    end
  end
end
