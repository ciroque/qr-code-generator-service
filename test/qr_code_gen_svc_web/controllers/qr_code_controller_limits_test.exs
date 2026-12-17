defmodule QrCodeGenSvcWeb.QrCodeControllerLimitsTest do
  # Not async: it fills the application's own limiter, and ExUnit runs
  # synchronous modules only once every async one has finished.
  use QrCodeGenSvcWeb.ConnCase, async: false

  alias QrCodeGenSvc.Limiter

  test "answers 503 with Retry-After while every slot is taken", %{conn: conn} do
    test = self()
    slots = :sys.get_state(Limiter).max

    holders =
      for _ <- 1..slots do
        Task.async(fn ->
          Limiter.run(fn ->
            send(test, {:holding, self()})

            receive do
              :release -> :ok
            end
          end)
        end)
      end

    workers = for _ <- 1..slots, do: elem(assert_receive({:holding, _worker}), 1)

    conn = post(conn, ~p"/api/qr-code", %{data: "hello"})
    assert %{"error" => "the service is busy; try again in a moment"} = json_response(conn, 503)
    assert get_resp_header(conn, "retry-after") == ["1"]

    Enum.each(workers, &send(&1, :release))
    Task.await_many(holders)

    assert build_conn() |> post(~p"/api/qr-code", %{data: "hello"}) |> json_response(200)
  end
end
