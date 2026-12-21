defmodule SefazDanfe.MixProject do
  use Mix.Project

  @version "0.2.0"
  @source_url "https://github.com/devaction-labs/sefaz_danfe"

  def project do
    [
      app: :sefaz_danfe,
      version: @version,
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      elixirc_paths: elixirc_paths(Mix.env()),
      name: "sefaz_danfe",
      source_url: @source_url,
      description:
        "DANFE (NF-e), DANFE NFC-e, DACTE (CT-e, CT-e OS) and DAMDFE (MDF-e) as PDF, " <>
          "drawn from the authorized XML with Typst. Reads the XML with sefaz_nfe.",
      package: [
        licenses: ["Apache-2.0"],
        files: ~w(lib priv/templates priv/fonts mix.exs README.md CHANGELOG.md LICENSE),
        links: %{"GitHub" => @source_url, "Changelog" => @source_url <> "/blob/main/CHANGELOG.md"}
      ],
      dialyzer: [plt_add_apps: [:mix]],
      docs: [
        main: "readme",
        extras: [
          "README.md",
          "guides/layouts.md",
          "CHANGELOG.md",
          {"LICENSE", [title: "License"]}
        ],
        assets: %{"guides/images" => "images"},
        groups_for_extras: [Guides: ["guides/layouts.md"]],
        groups_for_modules: [
          "Public API": [SefazDanfe, SefazDanfe.Contingency, SefazDanfe.ContingencyCode],
          Data: [
            SefazDanfe.Nfe.Data,
            SefazDanfe.Nfce.Data,
            SefazDanfe.Cte.Data,
            SefazDanfe.Mdfe.Data
          ],
          Internals: [
            SefazDanfe.Renderer,
            SefazDanfe.Barcode,
            SefazDanfe.QrCode,
            SefazDanfe.Format
          ]
        ],
        source_ref: "v#{@version}"
      ],
      aliases: aliases()
    ]
  end

  # `mix test` inside an alias would otherwise run in :dev and abort.
  def cli do
    [preferred_envs: [precommit: :test]]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:sefaz_nfe, "~> 0.5.0 or ~> 0.6.0"},
      {:typst, "== 0.4.5"},
      {:telemetry, "~> 1.3"},
      {:decimal, "~> 2.0 or ~> 3.0"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp aliases do
    [
      precommit: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --strict",
        "test"
      ]
    ]
  end
end
