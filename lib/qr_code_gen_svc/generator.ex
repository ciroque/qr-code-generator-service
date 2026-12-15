defmodule QrCodeGenSvc.Generator do
  @moduledoc "Renders arbitrary request data as an SVG QR code."

  # The most a version 40 QR code holds in byte mode at quartile error
  # correction. Anything longer cannot be encoded, so it is refused before
  # the encoder spends any time on it.
  @max_bytes 1663

  def max_bytes, do: @max_bytes

  def generate_qr_code(data) do
    string_data = convert_to_string(data)

    if byte_size(string_data) > @max_bytes do
      {:error, :too_large}
    else
      string_data
      |> QRCode.create(:quartile)
      |> QRCode.render()
    end
  end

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
