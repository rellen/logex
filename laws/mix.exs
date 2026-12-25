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
       github: "josevalim/lynx", ref: "e7146dad51c61b0c54799ac1e0db5cda5c3e28f8", only: :test}
    ]
  end
end
