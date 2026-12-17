defmodule QrCodeGenSvc.Encoder.Builtin do
  @moduledoc """
  The service's own QR encoder: byte mode, versions 1 to 40, all four
  levels of error correction.

  It makes the same codes the `qr_code` library made, module for module,
  with two exceptions: the library drew the timing modules at (6, 8) and
  (8, 6) light, and the standard has them dark, as here. It is many
  times faster, mostly from three things: Reed–Solomon by table lookups,
  generator polynomials built at compile time, and mask penalties scored
  in single passes over binaries.

  The steps:

    1. pick the smallest version the data fits (`Tables`)
    2. encode it in byte mode and pad it to the version's capacity
    3. split it into blocks and add correction codewords (`ReedSolomon`)
    4. interleave the blocks into the message
    5. lay the message out on the grid (`Layout`)
    6. choose and apply a mask (`Mask`)
    7. draw the function patterns, format and version information
  """

  @behaviour QrCodeGenSvc.Encoder

  alias QrCodeGenSvc.Encoder.Builtin.{Layout, Mask, ReedSolomon, Tables}
  alias QrCodeGenSvc.Matrix

  @byte_mode 0b0100

  @impl true
  def encode(data, level) when is_binary(data) and level in [:low, :medium, :quartile, :high] do
    case version_for(byte_size(data), level) do
      nil ->
        {:error, :data_too_long}

      version ->
        grid = Layout.grid(version, message(data, version, level))
        {mask, masked} = Mask.best(grid)
        {rows, _columns} = grid
        modules = Layout.modules(version, level, mask, {rows, masked})
        {:ok, %Matrix{size: Tables.size(version), rows: modules}}
    end
  end

  @doc "The smallest version that holds `bytes` bytes at `level`, or nil."
  @spec version_for(non_neg_integer(), QrCodeGenSvc.Encoder.level()) :: 1..40 | nil
  def version_for(bytes, level),
    do: Enum.find(1..40, &(bytes <= Tables.byte_capacity(&1, level)))

  @doc "The data and correction codewords, interleaved, with remainder bits."
  @spec message(binary(), 1..40, QrCodeGenSvc.Encoder.level()) :: bitstring()
  def message(data, version, level) do
    {ecc, b1, c1, b2, c2} = Tables.blocks(version, level)
    codewords = codewords(data, version, level)

    {blocks, <<>>} =
      Enum.map_reduce(List.duplicate(c1, b1) ++ List.duplicate(c2, b2), codewords, fn n, rest ->
        <<block::binary-size(n), rest::binary>> = rest
        {:binary.bin_to_list(block), rest}
      end)

    data_part = interleave(blocks)
    ecc_part = blocks |> Enum.map(&ReedSolomon.ecc(&1, ecc)) |> interleave()
    remainder = Tables.remainder_bits(version)

    <<:erlang.list_to_binary(data_part ++ ecc_part)::binary, 0::size(remainder)>>
  end

  # Mode, count, the bytes, a terminator of up to four zero bits, zeros to
  # the byte, then 0xEC and 0x11 by turns to fill the version.
  defp codewords(data, version, level) do
    capacity = Tables.data_codewords(version, level) * 8
    bits = <<@byte_mode::4, byte_size(data)::size(Tables.count_bits(version)), data::binary>>
    terminator = min(4, capacity - bit_size(bits))
    bits = <<bits::bitstring, 0::size(terminator)>>
    bits = <<bits::bitstring, 0::size(rem(8 - rem(bit_size(bits), 8), 8))>>
    pad = div(capacity - bit_size(bits), 8)

    <<bits::binary, pad_bytes(pad)::binary>>
  end

  defp pad_bytes(n) do
    for i <- 1..n//1, into: <<>>, do: if(rem(i, 2) == 1, do: <<0xEC>>, else: <<0x11>>)
  end

  # The first codeword of each block, then the second of each, and so on;
  # shorter blocks drop out when they run out.
  defp interleave(blocks), do: interleave(blocks, [])

  defp interleave([], acc), do: acc |> Enum.reverse() |> List.flatten()

  defp interleave(blocks, acc) do
    heads = for [h | _] <- blocks, do: h
    tails = for [_ | t] <- blocks, t != [], do: t
    interleave(tails, [heads | acc])
  end
end
