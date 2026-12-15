defmodule QrCodeGenSvc.Render.Eyes do
  @moduledoc """
  Draws the three finder patterns, the "eyes" scanners use to find and
  square up a code, as whole shapes rather than modules.

  Each eye is a 7×7 ring one module thick around a 3×3 centre, drawn as
  one path with the even-odd fill rule so the ring's hole stays clear.
  Every style keeps those proportions, which is what scanners look for.
  """

  alias QrCodeGenSvc.{Matrix, Render.Path}

  @styles [:square, :rounded, :circle]

  @doc "The eye style names, in the order the API lists them."
  def names, do: @styles

  @doc "Path data for all three eyes of `matrix` in `style`."
  @spec path(Matrix.t(), atom()) :: iodata()
  def path(%Matrix{} = matrix, style) when style in @styles do
    Enum.map(Matrix.finder_origins(matrix), fn {x, y} -> eye(x, y, style) end)
  end

  defp eye(x, y, :square) do
    [
      Path.rect(x, y, 7, 7, {0, 0, 0, 0}),
      Path.rect(x + 1, y + 1, 5, 5, {0, 0, 0, 0}),
      Path.rect(x + 2, y + 2, 3, 3, {0, 0, 0, 0})
    ]
  end

  defp eye(x, y, :rounded) do
    [
      Path.rounded_rect(x, y, 7, 7, 2),
      Path.rounded_rect(x + 1, y + 1, 5, 5, 1),
      Path.rounded_rect(x + 2, y + 2, 3, 3, 0.9)
    ]
  end

  defp eye(x, y, :circle) do
    [
      Path.circle(x + 3.5, y + 3.5, 3.5),
      Path.circle(x + 3.5, y + 3.5, 2.5),
      Path.circle(x + 3.5, y + 3.5, 1.5)
    ]
  end
end
