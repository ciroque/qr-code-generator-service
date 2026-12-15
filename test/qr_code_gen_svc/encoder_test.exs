defmodule QrCodeGenSvc.EncoderTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.{Encoder, Matrix}

  test "the adapter gives the library's modules unchanged" do
    {:ok, %QRCode.QR{matrix: rows}} = QRCode.create("hello", :quartile)
    {:ok, matrix} = Encoder.encode("hello", :quartile)

    assert matrix.size == length(rows)

    for {row, y} <- Enum.with_index(rows), {value, x} <- Enum.with_index(row) do
      assert Matrix.dark?(matrix, x, y) == (value == 1)
    end
  end

  test "a higher level of error correction needs a bigger code" do
    {:ok, low} = Encoder.encode(String.duplicate("a", 40), :low)
    {:ok, high} = Encoder.encode(String.duplicate("a", 40), :high)
    assert high.size > low.size
  end

  test "reports data too long to encode as an error" do
    assert {:error, _} = Encoder.encode(String.duplicate("x", 1300), :high)
  end
end
