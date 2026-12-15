defmodule QrCodeGenSvc.Render.Shape.Connected do
  @moduledoc """
  Modules that flow into their neighbours: a corner is rounded only where
  neither of the two modules beside it is dark, so runs of modules join
  into smooth shapes and lone modules become circles.
  """

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @radius 0.5

  @impl true
  def path(cells, dark?) do
    Enum.map(cells, fn {x, y} ->
      up = dark?.(x, y - 1)
      down = dark?.(x, y + 1)
      left = dark?.(x - 1, y)
      right = dark?.(x + 1, y)

      Path.rect(x, y, 1, 1, {
        corner(up, left),
        corner(up, right),
        corner(down, right),
        corner(down, left)
      })
    end)
  end

  defp corner(false, false), do: @radius
  defp corner(_, _), do: 0
end
