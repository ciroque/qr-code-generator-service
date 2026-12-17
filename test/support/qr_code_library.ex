defmodule QrCodeGenSvc.Encoder.QRCodeLibrary do
  @moduledoc """
  Adapts the `qr_code` library to `QrCodeGenSvc.Encoder`, for tests only.

  The service encoded with this library until `QrCodeGenSvc.Encoder.Builtin`
  replaced it. The tests keep it as a reference: the builtin encoder must
  give the same modules.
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
