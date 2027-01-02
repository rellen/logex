# The laws about logex's functions, proved for every input by Lynx and Lean (decision 703):
# a project of its own, so that logex keeps no dependency and `mix test` asks for no Lean.
# How to run it: docs/implementation/testing-laws.md. Lean's version is `lean-toolchain`'s,
# beside this file.
defmodule LogexLaws.MixProject do
  use Mix.Project

  def project do
    [app: :logex_laws, version: "0.1.0", elixir: "~> 1.20", deps: deps()]
  end

  defp deps do
    [
      {:logex, path: ".."},
      {:lynx,
       github: "josevalim/lynx", ref: "8a608bec35061df776cedc3dfd07a908fc79c113", only: :test}
    ]
  end
end
