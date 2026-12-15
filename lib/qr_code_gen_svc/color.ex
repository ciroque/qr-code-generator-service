defmodule QrCodeGenSvc.Color do
  @moduledoc """
  `#rrggbb` colours: parsing, and the WCAG contrast ratio used to keep
  styled codes scannable.
  """

  @type t :: String.t()

  @doc "Parses `#rrggbb` (any case). Returns the lower-case form."
  @spec parse(term()) :: {:ok, t()} | :error
  def parse("#" <> hex = color) when byte_size(hex) == 6 do
    if Regex.match?(~r/\A[0-9a-fA-F]{6}\z/, hex), do: {:ok, String.downcase(color)}, else: :error
  end

  def parse(_value), do: :error

  @doc "WCAG relative luminance, 0 for black to 1 for white."
  @spec luminance(t()) :: float()
  def luminance("#" <> hex) do
    {:ok, <<r, g, b>>} = Base.decode16(hex, case: :mixed)
    0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
  end

  defp channel(value) do
    c = value / 255
    if c <= 0.03928, do: c / 12.92, else: :math.pow((c + 0.055) / 1.055, 2.4)
  end

  @doc "WCAG contrast ratio between two colours, from 1 to 21."
  @spec contrast(t(), t()) :: float()
  def contrast(a, b) do
    [dark, light] = Enum.sort([luminance(a), luminance(b)])
    (light + 0.05) / (dark + 0.05)
  end
end
