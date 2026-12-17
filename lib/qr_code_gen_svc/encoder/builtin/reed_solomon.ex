defmodule QrCodeGenSvc.Encoder.Builtin.ReedSolomon do
  @moduledoc """
  Reed–Solomon error correction over GF(256), as QR codes use it
  (primitive polynomial x⁸ + x⁴ + x³ + x² + 1).

  Logs and antilogs are tuples, so a multiplication is two lookups, and
  the generator polynomial for each number of correction codewords QR
  uses is built once, at compile time.
  """

  import Bitwise

  {exp, _} =
    Enum.map_reduce(0..509, 1, fn _, x ->
      next = x <<< 1
      {x, if(next > 255, do: bxor(next, 0x11D), else: next)}
    end)

  # Doubled, so a sum of two logs needs no `rem`.
  @exp List.to_tuple(exp)

  @log exp
       |> Enum.take(255)
       |> Enum.with_index()
       |> Enum.reduce(:erlang.make_tuple(256, 0), fn {value, i}, log ->
         put_elem(log, value, i)
       end)

  mul = fn
    0, _ -> 0
    _, 0 -> 0
    a, b -> elem(@exp, elem(@log, a) + elem(@log, b))
  end

  # The generator (x - α⁰)(x - α¹)…(x - αⁿ⁻¹), without its leading 1, as the
  # logs of its coefficients: none is zero.
  @generators (for n <- [7, 10, 13, 15, 16, 17, 18, 20, 22, 24, 26, 28, 30], into: %{} do
                 poly =
                   Enum.reduce(0..(n - 1), [1], fn i, poly ->
                     root = elem(@exp, i)

                     {coefficients, last} =
                       Enum.map_reduce(poly, 0, fn c, carried ->
                         {bxor(c, carried), mul.(c, root)}
                       end)

                     coefficients ++ [last]
                   end)

                 {n, Enum.map(tl(poly), &elem(@log, &1))}
               end)

  @doc """
  The `n` correction codewords for `data`, a list of bytes: the remainder
  of data·xⁿ divided by the generator polynomial.
  """
  @spec ecc([byte()], pos_integer()) :: [byte()]
  def ecc(data, n) do
    generator = Map.fetch!(@generators, n)
    Enum.reduce(data, List.duplicate(0, n), &step(&1, &2, generator))
  end

  # One step of the division, as a shift register: feed `byte` in, and
  # subtract the generator scaled by whatever falls out of the top.
  defp step(byte, [top | rest], generator) do
    case bxor(byte, top) do
      0 -> rest ++ [0]
      factor -> scaled_add(rest, generator, elem(@log, factor))
    end
  end

  defp scaled_add([r | rest], [g | generator], log_factor),
    do: [bxor(r, elem(@exp, g + log_factor)) | scaled_add(rest, generator, log_factor)]

  defp scaled_add([], [g], log_factor), do: [elem(@exp, g + log_factor)]
end
