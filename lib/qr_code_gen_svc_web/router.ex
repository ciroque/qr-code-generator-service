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
end
