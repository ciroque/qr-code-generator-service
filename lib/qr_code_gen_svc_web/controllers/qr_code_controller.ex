defmodule QrCodeGenSvcWeb.QrCodeController do
  @moduledoc false

  use QrCodeGenSvcWeb, :controller

  require Logger

  alias QrCodeGenSvc.{CreateResponse, Generator}

  def index(conn, _params), do: json(conn, %{status: :ok})

  def create(conn, %{"data" => data}) when data not in [nil, ""] do
    case Generator.generate_qr_code(data) do
      {:ok, svg} ->
        json(conn, %CreateResponse{qr_code: svg, format: :svg})

      {:error, :too_large} ->
        conn
        |> put_status(:request_entity_too_large)
        |> json(%{error: "data is longer than #{Generator.max_bytes()} bytes"})

      {:error, reason} ->
        Logger.warning("QR code generation failed: #{inspect(reason)}")

        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "data could not be encoded as a QR code"})
    end
  end

  def create(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "missing required field: data"})
  end
end
