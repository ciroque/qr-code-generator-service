defmodule QrCodeGenSvc.Render.Fill do
  @moduledoc """
  The paint for a code's dark modules and eyes: a solid colour, or a
  linear gradient from the top-left corner to the bottom-right.

  The gradient is in user space across the whole code, so the modules and
  the eyes share one continuous gradient. Its id is derived from its
  colours, so several codes on one page never clash.
  """

  alias QrCodeGenSvc.{Render.Path, Style}

  @doc "Any `<defs>` the paint needs, for a code `size` modules across."
  @spec defs(Style.t(), pos_integer()) :: iodata()
  def defs(%Style{gradient: nil}, _size), do: []

  def defs(%Style{gradient: [from, to]} = style, size) do
    [
      ~s|<defs><linearGradient id="#{id(style)}" gradientUnits="userSpaceOnUse" |,
      ~s|x1="0" y1="0" x2="#{Path.num(size)}" y2="#{Path.num(size)}">|,
      ~s|<stop offset="0" stop-color="#{from}"/><stop offset="1" stop-color="#{to}"/>|,
      ~s|</linearGradient></defs>|
    ]
  end

  @doc "The value for a `fill` attribute."
  @spec paint(Style.t()) :: String.t()
  def paint(%Style{gradient: nil, color: color}), do: color
  def paint(%Style{} = style), do: "url(##{id(style)})"

  @doc "A single colour standing for the paint, for text such as a caption."
  @spec solid(Style.t()) :: String.t()
  def solid(%Style{gradient: nil, color: color}), do: color
  def solid(%Style{gradient: [from, _to]}), do: from

  defp id(%Style{gradient: [from, to]}),
    do: "qrcgs-fill-#{String.trim_leading(from, "#")}-#{String.trim_leading(to, "#")}"
end
