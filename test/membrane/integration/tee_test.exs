defmodule Membrane.Integration.TeeTest do
  @moduledoc false
  use ExUnit.Case, async: true
  use Bunch

  import Membrane.ChildrenSpec
  import Membrane.Testing.Assertions

  alias Membrane.Buffer
  alias Membrane.Testing.{Pipeline, Sink, Source}

  defmodule TeeBin do
    use Membrane.Bin

    def_input_pad :input, accepted_format: _any
    def_output_pad :output, accepted_format: _any
    def_options tee_pad: []

    @impl true
    def handle_init(_ctx, opts) do
      spec =
        bin_input()
        |> child(:tee, Membrane.Tee)
        |> via_out(opts.tee_pad)
        |> child(:filter, Membrane.Debug.Filter)
        |> bin_output()

      {[spec: spec], %{}}
    end
  end

  test "forwards input to three all outputs" do
    range = 1..100
    sinks = [:sink1, :sink2, :sink3, :sink_4]

    spec =
      [
        child(:src, %Source{output: range})
        |> child(:tee, Membrane.Tee)
      ] ++
        for sink <- sinks do
          pad = if sink in [:sink1, :sink2], do: :output, else: :push_output

          get_child(:tee)
          |> via_out(pad)
          |> child(sink, %Sink{})
        end

    pipeline = Pipeline.start_link_supervised!(spec: spec)

    for sink <- sinks do
      assert_end_of_stream(pipeline, ^sink, :input)
    end

    for element <- range, sink <- sinks do
      assert_sink_buffer(pipeline, sink, %Buffer{payload: ^element})
    end

    for {pad, sink} <- [push_output: :sink5, output: :sink6] do
      spec =
        get_child(:tee)
        |> via_out(pad)
        |> child(sink, %Sink{})

      Pipeline.execute_actions(pipeline, spec: spec)
    end

    for sink <- [:sink5, :sink6] do
      assert_sink_stream_format(pipeline, sink, %Membrane.RemoteStream{})
      assert_end_of_stream(pipeline, ^sink, :input)
    end

    Pipeline.terminate(pipeline)
  end

  for pad <- [:output, :push_output] do
    test "forwards input when #{pad} is linked before input" do
      spec = [
        child(:tee, Membrane.Tee) |> via_out(unquote(pad)) |> child(:sink, Sink),
        child(:src, %Source{output: 1..10}) |> get_child(:tee)
      ]

      pipeline = Pipeline.start_link_supervised!(spec: spec)
      assert_end_of_stream(pipeline, :sink, :input)

      for element <- 1..10 do
        assert_sink_buffer(pipeline, :sink, %Buffer{payload: ^element})
      end

      Pipeline.terminate(pipeline)
    end

    test "forwards input through #{pad} inside a bin" do
      spec =
        child(:src, %Source{output: 1..10})
        |> child(:bin, %TeeBin{tee_pad: unquote(pad)})
        |> child(:sink, Sink)

      pipeline = Pipeline.start_link_supervised!(spec: spec)
      assert_end_of_stream(pipeline, :sink, :input)

      for element <- 1..10 do
        assert_sink_buffer(pipeline, :sink, %Buffer{payload: ^element})
      end

      Pipeline.terminate(pipeline)
    end
  end
end
