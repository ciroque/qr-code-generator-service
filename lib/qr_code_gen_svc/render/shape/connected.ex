defmodule QrCodeGenSvc.Render.Shape.Connected do
  @moduledoc """
  Modules that flow into their neighbours: a corner is rounded only where
  neither of the two modules beside it is dark, so runs of modules join
  into smooth shapes and lone modules become circles.
  """

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @radius 0.5

  corner = fn
    false, false -> @radius
    _, _ -> 0
  end

  # A template for each of the 16 ways the neighbours can be dark, built
  # once. Indexed by `index/4`.
  @outlines List.to_tuple(
              for up <- [false, true],
                  down <- [false, true],
                  left <- [false, true],
                  right <- [false, true] do
                Path.cell_rect(
                  {corner.(up, left), corner.(up, right), corner.(down, right),
                   corner.(down, left)}
                )
              end
            )

  @impl true
  def path(cells, dark?) do
    Enum.map(cells, fn {x, y} ->
      index = index(dark?.(x, y - 1), dark?.(x, y + 1), dark?.(x - 1, y), dark?.(x + 1, y))
      Path.place(elem(@outlines, index), x, y)
    end)
  end

  defp index(up, down, left, right), do: bit(up, 8) + bit(down, 4) + bit(left, 2) + bit(right, 1)

  defp bit(true, value), do: value
  defp bit(false, _value), do: 0
end
