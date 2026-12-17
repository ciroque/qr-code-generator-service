defmodule QrCodeGenSvc.Encoder.BuiltinTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Encoder.{Builtin, QRCodeLibrary}
  alias QrCodeGenSvc.Encoder.Builtin.{ReedSolomon, Tables}
  alias QrCodeGenSvc.{Matrix, Render.Svg, Scanner}

  @levels [:low, :medium, :quartile, :high]

  # {x, y} of the two timing modules the library drew light: row 6 at
  # column 8, and row 8 at column 6. The standard, and the builtin
  # encoder, have them dark.
  @timing_fixes [{8, 6}, {6, 8}]

  defp differences(a, b) do
    for y <- 0..(a.size - 1),
        x <- 0..(a.size - 1),
        Matrix.dark?(a, x, y) != Matrix.dark?(b, x, y),
        do: {x, y}
  end

  defp assert_same_as_library(data, level) do
    {:ok, ours} = Builtin.encode(data, level)
    {:ok, library} = QRCodeLibrary.encode(data, level)

    assert {byte_size(data), level, ours.size} == {byte_size(data), level, library.size}

    assert {byte_size(data), level, differences(ours, library)} ==
             {byte_size(data), level, @timing_fixes}
  end

  describe "matches the qr_code library" do
    # Full to capacity, so each case is the largest code of its version.
    # The levels take turns, so every version and every level is covered;
    # the library takes a few seconds over all of them.
    for version <- 1..40 do
      level = Enum.at(@levels, rem(version, 4))

      test "version #{version} at #{level}" do
        data = :crypto.strong_rand_bytes(Tables.byte_capacity(unquote(version), unquote(level)))
        assert_same_as_library(data, unquote(level))
      end
    end

    test "short texts of every length up to 120 bytes" do
      for n <- 0..120 do
        assert_same_as_library(:crypto.strong_rand_bytes(n), Enum.at(@levels, rem(n, 4)))
      end
    end

    test "text the service sees" do
      for data <- [
            "https://qrcgs.stochastica.xyz/",
            "héllo wörld ✓",
            "WIFI:S:home;T:WPA;P:secret;;"
          ],
          level <- @levels do
        assert_same_as_library(data, level)
      end
    end
  end

  describe "versions" do
    test "the smallest version that holds the data, and the next one up past it" do
      for version <- 1..39, level <- @levels do
        capacity = Tables.byte_capacity(version, level)
        assert Builtin.version_for(capacity, level) == version
        assert Builtin.version_for(capacity + 1, level) == version + 1
      end
    end

    test "byte capacities match the standard's table at the corners" do
      assert Tables.byte_capacity(1, :low) == 17
      assert Tables.byte_capacity(1, :high) == 7
      assert Tables.byte_capacity(40, :low) == 2953
      assert Tables.byte_capacity(40, :high) == 1273
    end

    test "data too long for version 40 is an error" do
      data = String.duplicate("x", Tables.byte_capacity(40, :high) + 1)
      assert Builtin.encode(data, :high) == {:error, :data_too_long}
    end
  end

  describe "the standard's worked values" do
    test "Reed–Solomon codewords for HELLO WORLD at 1-M" do
      data = [32, 91, 11, 120, 209, 114, 220, 77, 67, 64, 236, 17, 236, 17, 236, 17]
      assert ReedSolomon.ecc(data, 10) == [196, 35, 39, 119, 235, 215, 231, 226, 93, 23]
    end

    test "format and version information" do
      assert Tables.format_bits(:low, 0) == 0b111011111000100
      assert Tables.format_bits(:high, 7) == 0b000100000111011
      assert Tables.version_bits(7) == 0b000111110010010100
      assert Tables.version_bits(40) == 0b101000110001101001
    end
  end

  describe "scanning" do
    @describetag :scan

    test "codes of many versions and levels decode to their data" do
      for {bytes, level} <- [{10, :low}, {200, :medium}, {700, :quartile}, {1273, :high}] do
        data = :crypto.strong_rand_bytes(bytes) |> Base.url_encode64() |> binary_part(0, bytes)
        {:ok, matrix} = Builtin.encode(data, level)

        assert {bytes, level, Scanner.decode(Svg.render(matrix, %QrCodeGenSvc.Style{}))} ==
                 {bytes, level, {:ok, data}}
      end
    end
  end
end
