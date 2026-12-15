defmodule QrCodeGenSvc.Render.Shape.Square do
  @moduledoc "Plain square modules, the classic look."

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @impl true
  def path(cells, _dark?) do
    Enum.map(cells, fn {x, y} -> ["M", Path.num(x), " ", Path.num(y), "h1v1h-1Z"] end)
  end
end
