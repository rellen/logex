# Used by "mix format" run in laws/: a law is written without parentheses, as Lynx writes it.
[
  inputs: ["{mix,.formatter}.exs", "test/**/*.{ex,exs}"],
  locals_without_parens: [law: 2, laws: 2, cutoff: 1, postlude: 1]
]
