defmodule QrCodeGenSvc.Matrix do
  @moduledoc """
  An encoded QR code as a square grid of modules, without its quiet zone.

  This is the boundary between encoding and drawing: an encoder
  (`QrCodeGenSvc.Encoder`) produces one, and the renderers only ever read
  it, so neither side depends on the other's library.
  """

  @enforce_keys [:size, :rows]
  defstruct [:size, :rows]

  @typedoc "Column, row; 0-based from the top left."
  @type cell :: {non_neg_integer(), non_neg_integer()}

  @type t :: %__MODULE__{size: pos_integer(), rows: tuple()}

  # Each finder pattern (the "eyes") is 7 modules square.
  @finder_size 7

  @doc "Builds a matrix from rows of modules, each truthy or 1 for dark."
  @spec new([[0 | 1 | boolean()]]) :: t()
  def new(rows) do
    size = length(rows)

    unless Enum.all?(rows, &(length(&1) == size)),
      do: raise(ArgumentError, "a QR matrix must be square")

    %__MODULE__{
      size: size,
      rows:
        rows
        |> Enum.map(fn row -> row |> Enum.map(&dark_value?/1) |> List.to_tuple() end)
        |> List.to_tuple()
    }
  end

  defp dark_value?(value), do: value == 1 or value == true

  @doc "Whether the module at `{x, y}` is dark. Outside the grid is light."
  @spec dark?(t(), integer(), integer()) :: boolean()
  def dark?(%__MODULE__{size: size}, x, y) when x < 0 or y < 0 or x >= size or y >= size,
    do: false

  def dark?(%__MODULE__{rows: rows}, x, y), do: rows |> elem(y) |> elem(x)

  @doc "The dark cells, row by row."
  @spec dark_cells(t()) :: [cell()]
  def dark_cells(%__MODULE__{size: size} = matrix) do
    for y <- 0..(size - 1), x <- 0..(size - 1), dark?(matrix, x, y), do: {x, y}
  end

  @doc "The top-left cell of each of the three finder patterns."
  @spec finder_origins(t()) :: [cell()]
  def finder_origins(%__MODULE__{size: size}) do
    far = size - @finder_size
    [{0, 0}, {far, 0}, {0, far}]
  end

  def finder_size, do: @finder_size

  @doc "Whether `{x, y}` is part of one of the finder patterns."
  @spec in_finder?(t(), integer(), integer()) :: boolean()
  def in_finder?(%__MODULE__{} = matrix, x, y) do
    Enum.any?(finder_origins(matrix), fn {fx, fy} ->
      x >= fx and x < fx + @finder_size and y >= fy and y < fy + @finder_size
    end)
  end
end
