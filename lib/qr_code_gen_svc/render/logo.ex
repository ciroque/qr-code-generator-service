defmodule QrCodeGenSvc.Render.Logo do
  @moduledoc """
  A caller's logo in the middle of the code.

  The logo covers a centred square about a fifth of the code's width. The
  data modules under it are left out, and the logo sits on a pad of the
  background colour. Codes with a logo use the highest error correction
  (`:high`, about 30%), which recovers what the logo hides.

  Only PNG and JPEG are taken, checked by their leading bytes, never SVG:
  an embedded raster image cannot carry script.
  """

  alias QrCodeGenSvc.{Matrix, Render.Path}

  @enforce_keys [:mime, :base64]
  defstruct [:mime, :base64]

  @type t :: %__MODULE__{mime: String.t(), base64: String.t()}

  @max_bytes 64 * 1024
  @width_ratio 0.2

  @doc "The largest logo accepted, in bytes before base64."
  def max_bytes, do: @max_bytes

  @doc "Checks a base64-encoded PNG or JPEG from a request."
  @spec validate(term()) :: {:ok, t()} | {:error, String.t()}
  def validate(encoded) when is_binary(encoded) do
    with {:ok, image} <- decode(encoded),
         :ok <- size(image),
         {:ok, mime} <- mime(image) do
      {:ok, %__MODULE__{mime: mime, base64: Base.encode64(image)}}
    end
  end

  def validate(_value), do: {:error, "style.logo must be a base64-encoded PNG or JPEG"}

  # Checked against the encoded length first, so an oversized logo is
  # refused before it is decoded.
  defp decode(encoded) when byte_size(encoded) > div(@max_bytes * 4, 3) + 4,
    do: {:error, too_large()}

  defp decode(encoded) do
    case Base.decode64(encoded, ignore: :whitespace) do
      {:ok, image} -> {:ok, image}
      :error -> {:error, "style.logo must be a base64-encoded PNG or JPEG"}
    end
  end

  defp size(image) when byte_size(image) > @max_bytes, do: {:error, too_large()}
  defp size(_image), do: :ok

  defp too_large, do: "style.logo is larger than #{div(@max_bytes, 1024)} KiB"

  defp mime(<<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, _::binary>>), do: {:ok, "image/png"}
  defp mime(<<0xFF, 0xD8, 0xFF, _::binary>>), do: {:ok, "image/jpeg"}
  defp mime(_image), do: {:error, "style.logo must be a PNG or JPEG image"}

  @doc """
  The square the logo covers in a code `size` modules across, as
  `{first, side}` in module units: cells `first..first + side - 1` each way.
  Its side is odd, like the code's, so it centres on whole modules.
  """
  @spec area(pos_integer()) :: {non_neg_integer(), pos_integer()}
  def area(size) do
    side = max(round(size * @width_ratio), 5)
    side = if rem(side, 2) == rem(size, 2), do: side, else: side + 1
    {div(size - side, 2), side}
  end

  @doc "Whether the cell `{x, y}` is under the logo."
  @spec covers?({non_neg_integer(), pos_integer()}, Matrix.cell()) :: boolean()
  def covers?({first, side}, {x, y}),
    do: x >= first and x < first + side and y >= first and y < first + side

  @doc "The pad and image, in module units, for a code `size` modules across."
  @spec element(t(), pos_integer(), String.t()) :: iodata()
  def element(%__MODULE__{mime: mime, base64: base64}, size, background) do
    {first, side} = area(size)
    inset = 0.5

    [
      ~s|<path fill="#{background}" d="|,
      Path.rounded_rect(first, first, side, side, 1),
      ~s|"/>|,
      ~s|<image x="#{Path.num(first + inset)}" y="#{Path.num(first + inset)}" |,
      ~s|width="#{Path.num(side - 2 * inset)}" height="#{Path.num(side - 2 * inset)}" |,
      ~s|preserveAspectRatio="xMidYMid meet" href="data:#{mime};base64,#{base64}"/>|
    ]
  end
end
