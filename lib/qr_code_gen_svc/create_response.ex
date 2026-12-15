defmodule QrCodeGenSvc.CreateResponse do
  @moduledoc false

  @derive Jason.Encoder
  defstruct [:qr_code, :format, :version]
end
