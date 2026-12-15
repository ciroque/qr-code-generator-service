defmodule QrCodeGenSvcWeb.ProbezTest do
  use QrCodeGenSvcWeb.ConnCase, async: true

  for path <- ["/api/probez/livez", "/api/probez/readyz", "/api/probez/startz"] do
    test "GET #{path} returns OK", %{conn: conn} do
      assert %{"status" => "OK"} = conn |> get(unquote(path)) |> json_response(200)
    end
  end
end
