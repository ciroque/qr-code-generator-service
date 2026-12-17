defmodule QrCodeGenSvc.Encoder.Builtin.Layout do
  @moduledoc """
  Where everything goes on the grid.

  `grid/2` lays the message bits out before masking. Data cells hold their
  bit (0 or 1). Every other cell holds a placeholder for the kind of
  pattern it belongs to:

    * 2 finder
    * 3 separator
    * 4 alignment
    * 5 format or version information
    * 6 timing
    * 7 the dark module

  `Mask` scores masks against this grid, placeholders and all, and
  `modules/4` then turns the chosen masked grid into dark and light.
  """

  import Bitwise

  alias QrCodeGenSvc.Encoder.Builtin.Tables

  @finder 2
  @separator 3
  @alignment 4
  @reserved 5
  @timing 6
  @dark 7

  defmodule Geometry do
    @moduledoc false
    # `near` maps an index to the alignment centre within two modules of
    # it, or nil.
    defstruct [:version, :size, :near, :last]
  end

  @doc "A grid of `version` holding `message`, as rows and as columns of bytes."
  @spec grid(1..40, bitstring()) :: {[binary()], [binary()]}
  def grid(version, message) do
    geo = geometry(version)
    size = geo.size

    kinds =
      for c <- 0..(size - 1) do
        for(r <- 0..(size - 1), into: <<>>, do: <<kind(geo, r, c)>>)
      end
      |> List.to_tuple()

    columns = fill(kinds, size, message)

    rows =
      columns
      |> Enum.map(&:binary.bin_to_list/1)
      |> Enum.zip_with(&:erlang.list_to_binary/1)

    {rows, columns}
  end

  @doc """
  The final modules, row by row, from the unmasked `rows` and the same
  rows with the chosen mask applied.
  """
  @spec modules(1..40, QrCodeGenSvc.Encoder.level(), 0..7, {[binary()], [binary()]}) :: tuple()
  def modules(version, level, mask, {rows, masked}) do
    geo = geometry(version)
    format = Tables.format_bits(level, mask)
    version_bits = if version >= 7, do: Tables.version_bits(version)

    rows
    |> Enum.zip(masked)
    |> Enum.with_index()
    |> Enum.map(fn {{row, masked_row}, r} ->
      row_modules(row, masked_row, r, 0, geo, format, version_bits, [])
    end)
    |> List.to_tuple()
  end

  defp row_modules(<<kind, row::binary>>, <<value, masked::binary>>, r, c, geo, fmt, ver, acc) do
    dark = if kind <= 1, do: value == 1, else: dark?(kind, r, c, geo, fmt, ver)
    row_modules(row, masked, r, c + 1, geo, fmt, ver, [dark | acc])
  end

  defp row_modules(<<>>, <<>>, _r, _c, _geo, _fmt, _ver, acc),
    do: acc |> Enum.reverse() |> List.to_tuple()

  defp geometry(version) do
    size = Tables.size(version)
    centres = Tables.alignment_centres(version)

    near =
      List.to_tuple(for i <- 0..(size - 1), do: Enum.find(centres, &(abs(&1 - i) <= 2)))

    %Geometry{version: version, size: size, near: near, last: List.last(centres)}
  end

  # The placeholder at row `r`, column `c`, or 0 for a data cell. Where
  # patterns overlap, the later one in the standard's drawing order wins,
  # so the checks run from last drawn to first.
  defp kind(%Geometry{size: size} = geo, r, c) do
    cond do
      r == size - 8 and c == 8 -> @dark
      alignment?(geo, r, c) -> @alignment
      timing?(size, r, c) -> @timing
      true -> corner_kind(geo, r, c)
    end
  end

  # The patterns around the finders, in the corners.
  defp corner_kind(%Geometry{size: size} = geo, r, c) do
    cond do
      format?(size, r, c) or version_info?(geo, r, c) -> @reserved
      separator?(size, r, c) or separator?(size, c, r) -> @separator
      finder?(size, r, c) -> @finder
      true -> 0
    end
  end

  defp alignment?(%Geometry{near: near, last: last}, r, c) do
    case {elem(near, r), elem(near, c)} do
      {nil, _} -> false
      {_, nil} -> false
      # These three would sit on the finders.
      {6, 6} -> false
      {6, ^last} -> false
      {^last, 6} -> false
      _ -> true
    end
  end

  defp timing?(size, r, c),
    do: (r == 6 and c in 8..(size - 9)//1) or (c == 6 and r in 8..(size - 9)//1)

  defp format?(size, r, c),
    do: (r == 8 and (c <= 8 or c >= size - 8)) or (c == 8 and (r <= 8 or r >= size - 7))

  # Two 6×3 blocks, beside the top right and bottom left finders.
  defp version_info?(%Geometry{version: version}, _r, _c) when version < 7, do: false

  defp version_info?(%Geometry{size: size}, r, c),
    do: (r <= 5 and c in (size - 11)..(size - 9)) or (c <= 5 and r in (size - 11)..(size - 9))

  # The light line around each finder, along `line` (a row or, with the
  # arguments swapped, a column).
  defp separator?(size, line, along),
    do: (line == 7 and (along <= 7 or along >= size - 8)) or (line == size - 8 and along <= 7)

  defp finder?(size, r, c),
    do: (r <= 6 and (c <= 6 or c >= size - 7)) or (r >= size - 7 and c <= 6)

  # The message goes up and down two-column strips, right to left, starting
  # upward from the bottom right, and skipping column 6 (vertical timing).
  defp fill(kinds, size, message) do
    strips = Enum.to_list((size - 1)..7//-2) ++ [5, 3, 1]

    {filled, <<>>} =
      strips
      |> Enum.with_index()
      |> Enum.flat_map_reduce(message, fn {right, i}, bits ->
        rows = if rem(i, 2) == 0, do: (size - 1)..0//-1, else: 0..(size - 1)

        {right_col, left_col, bits} =
          strip(elem(kinds, right), elem(kinds, right - 1), rows, bits)

        {[{right, right_col}, {right - 1, left_col}], bits}
      end)

    filled = Map.new(filled)
    for c <- 0..(size - 1), do: Map.get(filled, c, elem(kinds, c))
  end

  defp strip(right, left, rows, bits) do
    {r_acc, l_acc, bits} =
      Enum.reduce(rows, {[], [], bits}, fn r, {r_acc, l_acc, bits} ->
        {rv, bits} = take(:binary.at(right, r), bits)
        {lv, bits} = take(:binary.at(left, r), bits)
        {[rv | r_acc], [lv | l_acc], bits}
      end)

    # Built in reverse of the walk: upward walks come out top to bottom.
    order = fn acc -> if first(rows) == 0, do: Enum.reverse(acc), else: acc end
    {:erlang.list_to_binary(order.(r_acc)), :erlang.list_to_binary(order.(l_acc)), bits}
  end

  defp first(first.._last//_step), do: first

  defp take(0, <<bit::1, rest::bitstring>>), do: {bit, rest}
  defp take(kind, bits), do: {kind, bits}

  # Function modules, drawn for real.
  defp dark?(@finder, r, c, %Geometry{size: size}, _fmt, _ver) do
    cr = if r <= 6, do: 3, else: size - 4
    cc = if c <= 6, do: 3, else: size - 4
    max(abs(r - cr), abs(c - cc)) != 2
  end

  defp dark?(@separator, _r, _c, _geo, _fmt, _ver), do: false

  defp dark?(@alignment, r, c, %Geometry{near: near}, _fmt, _ver),
    do: max(abs(r - elem(near, r)), abs(c - elem(near, c))) != 1

  defp dark?(@timing, r, c, _geo, _fmt, _ver), do: rem(r + c, 2) == 0
  defp dark?(@dark, _r, _c, _geo, _fmt, _ver), do: true

  defp dark?(@reserved, r, c, %Geometry{size: size}, fmt, _ver) when r == 8 or c == 8,
    do: (fmt >>> (14 - format_index(r, c, size)) &&& 1) == 1

  defp dark?(@reserved, r, c, %Geometry{size: size}, _fmt, ver) when r <= 5,
    do: version_bit(ver, r * 3 + c - (size - 11))

  defp dark?(@reserved, r, c, %Geometry{size: size}, _fmt, ver),
    do: version_bit(ver, c * 3 + r - (size - 11))

  # Which bit of the format string, counted from its most significant end,
  # goes at row `r`, column `c`. One copy runs along row 8 and down column 8
  # by the top left finder; the other is split between the other two.
  defp format_index(8, c, _size) when c <= 5, do: c
  defp format_index(8, 7, _size), do: 6
  defp format_index(8, 8, _size), do: 7
  defp format_index(8, c, size), do: 7 + c - (size - 8)
  defp format_index(r, 8, _size) when r <= 5, do: 14 - r
  defp format_index(7, 8, _size), do: 8
  defp format_index(r, 8, size), do: size - 1 - r
  defp version_bit(bits, i), do: (bits >>> i &&& 1) == 1
end
