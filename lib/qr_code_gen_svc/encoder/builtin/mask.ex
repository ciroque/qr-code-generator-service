defmodule QrCodeGenSvc.Encoder.Builtin.Mask do
  @moduledoc """
  Picks the mask pattern, by the four penalty rules of the standard.

  It scores the same grid the `qr_code` library scored, so it picks the
  same mask and the codes this service makes keep their look: function
  patterns still hold their placeholders (see `Layout`), which the mask
  flips too, and which count in the rules as they stand. In rule 4 that
  means every cell adds its value, not just dark ones.

  Each mask is applied a row at a time with `:crypto.exor/2`, against
  rows of mask bits precomputed here. The patterns repeat every 12 rows
  and columns, so 12 rows per mask cover any size. Columns get their own
  table, so the column rules read straight through binaries too.
  """

  @max_size 177
  @period 12

  applies? = fn
    0, r, c -> rem(r + c, 2) == 0
    1, r, _c -> rem(r, 2) == 0
    2, _r, c -> rem(c, 3) == 0
    3, r, c -> rem(r + c, 3) == 0
    4, r, c -> rem(div(r, 2) + div(c, 3), 2) == 0
    5, r, c -> rem(r * c, 2) + rem(r * c, 3) == 0
    6, r, c -> rem(rem(r * c, 2) + rem(r * c, 3), 2) == 0
    7, r, c -> rem(rem(r + c, 2) + rem(r * c, 3), 2) == 0
  end

  bit = fn mask, r, c -> if applies?.(mask, r, c), do: 1, else: 0 end

  # elem(elem(@rows, mask), rem(r, 12)): mask bits along row r.
  @rows List.to_tuple(
          for mask <- 0..7 do
            List.to_tuple(
              for r <- 0..(@period - 1) do
                for c <- 0..(@max_size - 1), into: <<>>, do: <<bit.(mask, r, c)>>
              end
            )
          end
        )

  # elem(elem(@columns, mask), rem(c, 12)): mask bits down column c.
  @columns List.to_tuple(
             for mask <- 0..7 do
               List.to_tuple(
                 for c <- 0..(@period - 1) do
                   for r <- 0..(@max_size - 1), into: <<>>, do: <<bit.(mask, r, c)>>
                 end
               )
             end
           )

  @finder_like [<<1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0>>, <<0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1>>]

  @doc """
  The mask with the lowest penalty, the lowest number on a tie, and the
  rows of `grid` with it applied.
  """
  @spec best({[binary()], [binary()]}) :: {0..7, [binary()]}
  def best({rows, columns}) do
    size = length(rows)
    patterns = Enum.map(@finder_like, &:binary.compile_pattern/1)

    {_penalty, mask, masked} =
      0..7
      |> Enum.map(fn mask ->
        masked_rows = apply_mask(rows, elem(@rows, mask), size)
        masked_columns = apply_mask(columns, elem(@columns, mask), size)
        {penalty(masked_rows, masked_columns, size, patterns), mask, masked_rows}
      end)
      |> Enum.min_by(fn {penalty, mask, _} -> {penalty, mask} end)

    {mask, masked}
  end

  @doc "Applies `mask` to rows, for tests."
  @spec apply_rows([binary()], 0..7) :: [binary()]
  def apply_rows(rows, mask), do: apply_mask(rows, elem(@rows, mask), length(rows))

  defp apply_mask(lines, table, size) do
    lines
    |> Enum.with_index()
    |> Enum.map(fn {line, i} ->
      :crypto.exor(line, binary_part(elem(table, rem(i, @period)), 0, size))
    end)
  end

  defp penalty(rows, columns, size, patterns) do
    {runs, total} = Enum.reduce(rows, {0, 0}, fn row, {p, sum} -> runs_and_sum(row, p, sum) end)
    runs = Enum.reduce(columns, runs, &runs/2)
    finder_like = Enum.reduce(rows ++ columns, 0, &(finder_like(&1, patterns) + &2))
    blocks = blocks(rows, 0)
    runs + blocks + finder_like + balance(total, size)
  end

  # Rule 1: a run of five alike scores 3, and each one more scores 1.
  defp runs(<<first, rest::binary>>, acc), do: run(rest, first, 1, acc)

  defp run(<<v, rest::binary>>, v, n, acc), do: run(rest, v, n + 1, acc)
  defp run(<<v, rest::binary>>, _prev, n, acc), do: run(rest, v, 1, acc + run_score(n))
  defp run(<<>>, _prev, n, acc), do: acc + run_score(n)

  defp run_score(n) when n >= 5, do: n - 2
  defp run_score(_n), do: 0

  # Rows also sum their cells, for rule 4.
  defp runs_and_sum(<<first, rest::binary>>, acc, sum),
    do: run_sum(rest, first, 1, acc, sum + first)

  defp run_sum(<<v, rest::binary>>, v, n, acc, sum), do: run_sum(rest, v, n + 1, acc, sum + v)

  defp run_sum(<<v, rest::binary>>, _prev, n, acc, sum),
    do: run_sum(rest, v, 1, acc + run_score(n), sum + v)

  defp run_sum(<<>>, _prev, n, acc, sum), do: {acc + run_score(n), sum}

  # Rule 2: 3 for each 2×2 block whose cells add up to 0 or 4.
  defp blocks([a, b | rest], acc), do: blocks([b | rest], block_pair(a, b, acc))
  defp blocks(_rows, acc), do: acc

  defp block_pair(<<x, a::binary>>, <<y, b::binary>>, acc), do: block_pair(a, b, x + y, acc)

  defp block_pair(<<x, a::binary>>, <<y, b::binary>>, prev, acc) do
    column = x + y
    sum = prev + column
    acc = if sum == 0 or sum == 4, do: acc + 3, else: acc
    block_pair(a, b, column, acc)
  end

  defp block_pair(<<>>, <<>>, _prev, acc), do: acc

  # Rule 3: 40 for each 1:1:3:1:1 finder look-alike with four light on one
  # side. Neither pattern can overlap itself, so non-overlapping matches
  # count them all.
  defp finder_like(line, patterns),
    do: Enum.reduce(patterns, 0, &(length(:binary.matches(line, &1)) * 40 + &2))

  # Rule 4: 10 for each 5% the share of dark is away from 50%.
  defp balance(total, size) do
    percent = div(total * 100, size * size)
    lower = percent - rem(percent, 5)
    div(min(abs(lower - 50), abs(lower - 45)), 5) * 10
  end
end
