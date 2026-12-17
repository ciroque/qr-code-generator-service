defmodule QrCodeGenSvcWeb.QrCodeController do
  @moduledoc """
  Creates QR codes.

  The response shape comes from the `Accept` header:

    * `image/png` or `image/svg+xml`: the image itself is the body.
    * anything else (`application/json`, `*/*`, none): JSON,
      `{"format": "svg" | "png", "qr_code": ..., "version": ...}`. SVG is the markup; PNG is
      base64-encoded. The optional `format` field in the request picks
      which, and defaults to `"svg"`.

  A request may give both, as long as they agree. An optional `caption`
  prints a line of text under the code, in the optional `font` (see
  `QrCodeGenSvc.Font`), and an optional `style` object
  changes how it looks (see `QrCodeGenSvc.Style`), in either format.
  Errors are always JSON.
  """

  use QrCodeGenSvcWeb, :controller

  require Logger

  alias QrCodeGenSvc.{Caption, CreateResponse, Font, Generator, Limiter, Style}

  @content_types %{svg: "image/svg+xml", png: "image/png"}

  def index(conn, _params), do: json(conn, %{status: :ok, version: QrCodeGenSvc.version()})

  def create(conn, %{"data" => data} = params) when data not in [nil, ""] do
    # The response varies with Accept, so caches must key on it.
    conn = put_resp_header(conn, "vary", "accept")

    with {:ok, requested} <- requested_format(params),
         {:ok, response, format} <- response_format(conn, requested),
         {:ok, caption} <- caption(params),
         {:ok, font} <- font(params),
         {:ok, style} <- style(params),
         {:ok, image} <-
           Limiter.run(fn ->
             Generator.generate_qr_code(data, format, caption: caption, font: font, style: style)
           end) do
      send_image(conn, response, format, image)
    else
      {:error, :busy} ->
        conn
        |> put_resp_header("retry-after", "1")
        |> error(:service_unavailable, "the service is busy; try again in a moment")

      {:error, reason} when reason in [:heap_limit, :timeout] ->
        Logger.warning("QR code generation stopped: #{reason}")

        error(
          conn,
          :service_unavailable,
          "that QR code took too much to make; try a simpler style"
        )

      {:error, {:too_large, max}} ->
        error(conn, :request_entity_too_large, "data is longer than #{max} bytes")

      {:error, {:bad_request, message}} ->
        error(conn, :bad_request, message)

      {:error, reason} ->
        Logger.warning("QR code generation failed: #{inspect(reason)}")
        error(conn, :unprocessable_entity, "data could not be encoded as a QR code")
    end
  end

  def create(conn, _params), do: error(conn, :bad_request, "missing required field: data")

  # The body's optional "format" field. Never String.to_atom on input.
  defp requested_format(%{"format" => format}) when format in [nil, ""], do: {:ok, nil}

  defp requested_format(%{"format" => format}) do
    case Enum.find(Generator.formats(), &(Atom.to_string(&1) == format)) do
      nil -> {:error, {:bad_request, "format must be one of: svg, png"}}
      found -> {:ok, found}
    end
  end

  defp requested_format(_params), do: {:ok, nil}

  defp caption(params) do
    case Caption.validate(Map.get(params, "caption")) do
      {:ok, caption} -> {:ok, caption}
      {:error, message} -> {:error, {:bad_request, message}}
    end
  end

  defp font(params) do
    case Font.validate(Map.get(params, "font")) do
      {:ok, font} -> {:ok, font}
      {:error, message} -> {:error, {:bad_request, message}}
    end
  end

  defp style(params) do
    case Style.validate(Map.get(params, "style")) do
      {:ok, style} -> {:ok, style}
      {:error, message} -> {:error, {:bad_request, message}}
    end
  end

  # The router's accepts plug has already picked json, png or svg from
  # the Accept header (json when it says */* or nothing).
  defp response_format(conn, requested) do
    case {get_format(conn), requested} do
      {"json", nil} -> {:ok, :json, :svg}
      {"json", format} -> {:ok, :json, format}
      {accepted, nil} -> {:ok, :raw, String.to_existing_atom(accepted)}
      {accepted, format} -> raw_matching(accepted, format)
    end
  end

  defp raw_matching(accepted, format) do
    if Atom.to_string(format) == accepted do
      {:ok, :raw, format}
    else
      {:error,
       {:bad_request,
        "format #{format} conflicts with Accept: #{@content_types[String.to_existing_atom(accepted)]}"}}
    end
  end

  defp send_image(conn, :raw, format, image) do
    conn
    |> put_resp_content_type(@content_types[format], nil)
    |> send_resp(200, image)
  end

  defp send_image(conn, :json, :svg, svg),
    do: json(conn, %CreateResponse{qr_code: svg, format: :svg, version: QrCodeGenSvc.version()})

  defp send_image(conn, :json, :png, png),
    do:
      json(conn, %CreateResponse{
        qr_code: Base.encode64(png),
        format: :png,
        version: QrCodeGenSvc.version()
      })

  defp error(conn, status, message) do
    conn
    |> put_status(status)
    |> json(%{error: message})
  end
end
