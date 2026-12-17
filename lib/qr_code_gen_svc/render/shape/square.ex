defmodule QrCodeGenSvc.Render.Shape.Square do
  @moduledoc """
  Plain square modules, the classic look. Each run of dark modules along a
  row is drawn as one rectangle, which halves the path and the time to
  rasterise it, and draws exactly the same pixels.
  """

  @behaviour QrCodeGenSvc.Render.Shape

  @impl true
  def path(cells, _dark?), do: cells |> runs() |> Enum.map(&run/1)

  # Cells arrive row by row, left to right: merge each unbroken stretch of a
  # row into {x, y, length}.
  defp runs([]), do: []

  defp runs([{x, y} | rest]) do
    {runs, current} =
      Enum.reduce(rest, {[], {x, y, 1}}, fn
        {cx, y}, {runs, {x, y, n}} when cx == x + n -> {runs, {x, y, n + 1}}
        {cx, cy}, {runs, current} -> {[current | runs], {cx, cy, 1}}
      end)

    Enum.reverse([current | runs])
  end

  defp run({x, y, n}) do
    n = Integer.to_string(n)
    ["M", Integer.to_string(x), " ", Integer.to_string(y), "h", n, "v1h-", n, "Z"]
  end
end
