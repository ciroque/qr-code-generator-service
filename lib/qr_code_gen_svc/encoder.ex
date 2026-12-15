defmodule QrCodeGenSvc.Encoder do
  @moduledoc """
  Turns bytes into a `QrCodeGenSvc.Matrix`.

  The port side of an adapter: the rest of the service depends on this
  behaviour, never on a QR library directly. The adapter in use is
  `QrCodeGenSvc.Encoder.QRCodeLibrary`, unless the `:encoder` key of the
  `:qr_code_gen_svc` application config names another.
  """

  alias QrCodeGenSvc.Matrix

  @typedoc """
  Error correction: how much of the code can be damaged or covered and
  still scan, about 7%, 15%, 25% or 30%. More correction leaves less room
  for data.
  """
  @type level :: :low | :medium | :quartile | :high

  @callback encode(binary(), level()) :: {:ok, Matrix.t()} | {:error, term()}

  @adapter Application.compile_env(
             :qr_code_gen_svc,
             :encoder,
             QrCodeGenSvc.Encoder.QRCodeLibrary
           )

  @doc "Encodes `data` with the configured adapter."
  @spec encode(binary(), level()) :: {:ok, Matrix.t()} | {:error, term()}
  def encode(data, level), do: @adapter.encode(data, level)
end
