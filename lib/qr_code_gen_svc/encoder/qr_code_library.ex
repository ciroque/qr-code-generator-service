defmodule QrCodeGenSvc.Encoder.QRCodeLibrary do
  @moduledoc """
  Adapts the `qr_code` library to `QrCodeGenSvc.Encoder`.

  Only the library's encoder is used: its `%QRCode.QR{}` result is
  translated into our own `QrCodeGenSvc.Matrix`, and drawing is done by
  `QrCodeGenSvc.Render`.
  """

  @behaviour QrCodeGenSvc.Encoder

  alias QrCodeGenSvc.Matrix

  @impl true
  def encode(data, level) when is_binary(data) do
    case QRCode.create(data, level) do
      {:ok, %QRCode.QR{matrix: rows}} -> {:ok, Matrix.new(rows)}
      {:error, reason} -> {:error, reason}
    end
  end
end
