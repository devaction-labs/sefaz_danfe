defmodule SefazDanfe.GoldenTest do
  # not async: rendering emits the telemetry span that SefazDanfeTest listens to
  use ExUnit.Case, async: false

  alias SefazDanfe.Test.Golden

  # Regenerate the expected files with: GOLDEN_UPDATE=1 mix test test/golden

  for %{name: name} = golden <- Golden.cases() do
    @golden Macro.escape(golden)

    describe name do
      test "text" do
        pdf = Golden.render!(unquote(@golden))
        assert :ok = Golden.check_text(unquote(name), Golden.text(pdf))
      end

      @tag :golden_image
      @tag :tmp_dir
      test "image", %{tmp_dir: dir} do
        pages = unquote(@golden) |> Golden.render!() |> Golden.rasterize(dir, 50)
        assert :ok = Golden.check_images(unquote(name), pages)
      end
    end
  end
end
