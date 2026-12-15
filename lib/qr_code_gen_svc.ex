defmodule QrCodeGenSvc do
  @moduledoc """
  QR Code Generation Service: renders request data as QR codes.
  """

  @doc """
  The running service's version, as set in `mix.exs` and carried in the
  release's application spec.
  """
  @spec version() :: String.t()
  def version do
    case Application.spec(:qr_code_gen_svc, :vsn) do
      nil -> "unknown"
      vsn -> to_string(vsn)
    end
  end
end
