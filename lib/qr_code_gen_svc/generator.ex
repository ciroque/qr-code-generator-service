defmodule QrCodeGenSvc.Generator do
  @moduledoc """
  Renders arbitrary request data as a QR code, in SVG or PNG.

  Encoding goes through `QrCodeGenSvc.Encoder`; drawing is done by
  `QrCodeGenSvc.Render.Svg` and `QrCodeGenSvc.Render.Png`.
  """

  alias QrCodeGenSvc.{Caption, Encoder, Style}
  alias QrCodeGenSvc.Render.{Fill, Png, Svg}

  # The most a version 40 QR code holds in byte mode at each level of error
  # correction. Anything longer cannot be encoded, so it is refused before
  # the encoder spends any time on it.
  @max_bytes %{low: 2953, medium: 2331, quartile: 1663, high: 1273}
  @level :quartile
  @logo_level :high

  @formats [:svg, :png]

  @type format :: :svg | :png

  @doc "The most bytes of data a code can hold at the default error correction."
  def max_bytes, do: max_bytes(@level)

  @doc "The most bytes of data a code can hold at `level`."
  def max_bytes(level), do: Map.fetch!(@max_bytes, level)

  @doc "The output formats generate_qr_code/3 can render."
  def formats, do: @formats

  @doc """
  Renders `data` as a QR code. Returns `{:ok, binary}`: SVG markup for
  `:svg`, PNG bytes for `:png`.

  Options:

    * `:caption` - a line of text to print under the code (SVG only),
      already checked with `QrCodeGenSvc.Caption.validate/1`.
    * `:style` - a `QrCodeGenSvc.Style`, already checked with
      `QrCodeGenSvc.Style.validate/1`. Anything but the default needs SVG.

  Errors: `{:too_large, max_bytes}`, `:caption_needs_svg`,
  `:style_needs_svg`, or the encoder's own error.
  """
  @spec generate_qr_code(term(), format(), keyword()) :: {:ok, binary()} | {:error, term()}
  def generate_qr_code(data, format \\ :svg, opts \\ []) when format in @formats do
    string_data = convert_to_string(data)
    caption = Keyword.get(opts, :caption)
    style = Keyword.get(opts, :style) || %Style{}
    level = level(style)
    max = max_bytes(level)

    cond do
      byte_size(string_data) > max ->
        {:error, {:too_large, max}}

      caption != nil and format != :svg ->
        {:error, :caption_needs_svg}

      not Style.default?(style) and format != :svg ->
        {:error, :style_needs_svg}

      true ->
        with {:ok, matrix} <- Encoder.encode(string_data, level) do
          matrix |> draw(format, style) |> add_caption(caption, style)
        end
    end
  end

  @doc "The error correction a code in `style` uses: higher with a logo, which hides modules."
  def level(%Style{logo: nil}), do: @level
  def level(%Style{}), do: @logo_level

  defp draw(matrix, :svg, style), do: Svg.render(matrix, style)
  defp draw(matrix, :png, _style), do: Png.render(matrix)

  defp add_caption(image, nil, _style), do: {:ok, image}

  defp add_caption(svg, caption, style),
    do: Caption.add(svg, caption, color: Fill.solid(style), background: style.background)

  # Helper function to convert various data types to strings
  defp convert_to_string(data) when is_binary(data), do: data
  defp convert_to_string(data) when is_integer(data), do: Integer.to_string(data)
  defp convert_to_string(data) when is_float(data), do: Float.to_string(data)
  defp convert_to_string(data) when is_atom(data), do: Atom.to_string(data)

  defp convert_to_string(data) when is_list(data) do
    # Handle charlists and regular lists
    if List.ascii_printable?(data) do
      List.to_string(data)
    else
      inspect(data)
    end
  end

  defp convert_to_string(data) when is_map(data), do: Jason.encode!(data)
  defp convert_to_string(data) when is_tuple(data), do: inspect(data)
  defp convert_to_string(data), do: inspect(data)
end
