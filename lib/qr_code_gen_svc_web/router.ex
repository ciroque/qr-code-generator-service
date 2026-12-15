defmodule QrCodeGenSvcWeb.Router do
  use QrCodeGenSvcWeb, :router

  pipeline :api do
    # json first: it is what */* and a missing Accept header get.
    plug :accepts, ["json", "png", "svg"]
    plug QrCodeGenSvcWeb.Plugs.VersionHeader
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

  # Enable LiveDashboard in development
  if Application.compile_env(:qr_code_gen_svc, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through [:fetch_session, :protect_from_forgery]

      live_dashboard "/dashboard", metrics: QrCodeGenSvcWeb.Telemetry
    end
  end
end
