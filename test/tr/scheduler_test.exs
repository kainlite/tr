defmodule Tr.SchedulerTest do
  use ExUnit.Case, async: true

  defp tasks(jobs), do: Enum.map(jobs, fn {_schedule, task} -> task end)

  test "the sponsors fetch is not scheduled, in the config or in the running scheduler" do
    configured = :tr |> Application.fetch_env!(Tr.Scheduler) |> Keyword.fetch!(:jobs)

    refute Enum.any?(tasks(configured), &match?({Tr.Sponsors, _, _}, &1))

    running = Enum.map(Tr.Scheduler.jobs(), fn {_name, job} -> job.task end)
    refute Enum.any?(running, &match?({Tr.Sponsors, _, _}, &1))
  end

  test "the other jobs keep running" do
    configured = :tr |> Application.fetch_env!(Tr.Scheduler) |> Keyword.fetch!(:jobs)

    assert tasks(configured) == [
             {Tr.Tracker, :start, []},
             {Tr.Approver, :start, []},
             {Tr.CrossPoster, :start, []}
           ]

    assert Tr.Scheduler.jobs()
           |> Enum.map(fn {_name, job} -> job.task end)
           |> Enum.sort() ==
             Enum.sort(tasks(configured))
  end

  test "the sponsor feature's code is still there to bring back" do
    for module <- [Tr.Sponsors, Tr.SponsorsCache, Tr.Vault, Tr.Encrypt, Tr.Decrypt, Tr.CryptUtils] do
      assert Code.ensure_loaded?(module), "#{inspect(module)} is gone"
    end

    assert function_exported?(Tr.Sponsors, :start, 0)
    assert File.dir?("priv/encrypted/en")
    assert File.dir?("priv/encrypted/es")
  end
end
