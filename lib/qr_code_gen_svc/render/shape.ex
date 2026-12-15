defmodule QrCodeGenSvc.Render.Shape do
  @moduledoc """
  How each data module is drawn: a strategy chosen by name.

  An implementation gets the dark cells to draw (finder patterns and any
  logo area already removed) and a function telling whether any cell is
  dark, for shapes that join their neighbours. It returns SVG path data in
  module units, where the cell `{x, y}` covers `x..x+1` and `y..y+1`.
  """

  alias QrCodeGenSvc.Matrix

  @callback path([Matrix.cell()], (integer(), integer() -> boolean())) :: iodata()

  @shapes [
    square: QrCodeGenSvc.Render.Shape.Square,
    dots: QrCodeGenSvc.Render.Shape.Dots,
    rounded: QrCodeGenSvc.Render.Shape.Rounded,
    connected: QrCodeGenSvc.Render.Shape.Connected
  ]

  @doc "The shape names, in the order the API lists them."
  def names, do: Keyword.keys(@shapes)

  @doc "The module implementing `name`."
  @spec module(atom()) :: module()
  def module(name), do: Keyword.fetch!(@shapes, name)
end
