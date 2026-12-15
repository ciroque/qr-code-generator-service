defmodule QrCodeGenSvc.MatrixTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Matrix

  @rows [[1, 0, 1], [0, 1, 0], [1, 1, 0]]

  test "reads dark modules, and treats outside the grid as light" do
    matrix = Matrix.new(@rows)

    assert matrix.size == 3
    assert Matrix.dark?(matrix, 0, 0)
    refute Matrix.dark?(matrix, 1, 0)
    refute Matrix.dark?(matrix, -1, 0)
    refute Matrix.dark?(matrix, 3, 1)
    assert Matrix.dark_cells(matrix) == [{0, 0}, {2, 0}, {1, 1}, {0, 2}, {1, 2}]
  end

  test "refuses a grid that isn't square" do
    assert_raise ArgumentError, fn -> Matrix.new([[1, 0], [1]]) end
  end

  test "knows where the finder patterns are" do
    matrix = Matrix.new(List.duplicate(List.duplicate(0, 21), 21))

    assert Matrix.finder_origins(matrix) == [{0, 0}, {14, 0}, {0, 14}]
    assert Matrix.in_finder?(matrix, 6, 6)
    assert Matrix.in_finder?(matrix, 20, 0)
    assert Matrix.in_finder?(matrix, 0, 20)
    refute Matrix.in_finder?(matrix, 7, 7)
    refute Matrix.in_finder?(matrix, 20, 20)
  end
end
