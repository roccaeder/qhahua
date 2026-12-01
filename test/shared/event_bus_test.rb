require "test_helper"

class EventBusTest < ActiveSupport::TestCase
  EVENT = "testing.something_happened"

  setup { @subscribers = [] }
  teardown { @subscribers.each { |subscriber| EventBus.unsubscribe(subscriber) } }

  test "a subscriber receives the published payload" do
    received = nil
    subscribe { |payload| received = payload }

    EventBus.publish(EVENT, organization_id: 1, batch_id: 7)

    assert_equal({ organization_id: 1, batch_id: 7 }, received)
  end

  test "every subscriber of the event is notified" do
    calls = []
    subscribe { calls << :first }
    subscribe { calls << :second }

    EventBus.publish(EVENT, organization_id: 1)

    assert_equal %i[first second], calls
  end

  test "subscribers of other events are not notified" do
    called = false
    @subscribers << EventBus.subscribe("testing.other_thing_happened") { called = true }

    EventBus.publish(EVENT, organization_id: 1)

    assert_not called
  end

  test "a failing subscriber does not break the publisher nor other subscribers" do
    reached = false
    subscribe { raise "boom" }
    subscribe { reached = true }

    assert_error_reported(RuntimeError) do
      assert_nothing_raised { EventBus.publish(EVENT, organization_id: 1) }
    end
    assert reached, "the second subscriber must still be called"
  end

  test "subscribers receive a frozen payload" do
    received = nil
    subscribe { |payload| received = payload }
    original = { organization_id: 1 }

    EventBus.publish(EVENT, original)

    assert received.frozen?
    assert_not original.frozen?, "the publisher's hash must not be frozen"
  end

  test "publishing without organization_id raises" do
    error = assert_raises(EventBus::InvalidEvent) { EventBus.publish(EVENT, batch_id: 7) }

    assert_includes error.message, "organization_id"
  end

  test "publishing a payload that is not a Hash raises" do
    assert_raises(EventBus::InvalidEvent) { EventBus.publish(EVENT, nil) }
  end

  test "event names must look like module.past_event" do
    [ "batchcompleted", "Ingestion.BatchCompleted", "ingestion.batch-completed", "a.b.c", :symbol ].each do |name|
      assert_raises(EventBus::InvalidEvent, "#{name.inspect} should be rejected") do
        EventBus.publish(name, organization_id: 1)
      end
    end
  end

  test "subscribing validates the event name and requires a block" do
    assert_raises(EventBus::InvalidEvent) { EventBus.subscribe("bad name") { } }
    assert_raises(ArgumentError) { EventBus.subscribe(EVENT) }
  end

  test "an unsubscribed handler is no longer called" do
    calls = 0
    subscriber = EventBus.subscribe(EVENT) { calls += 1 }

    EventBus.unsubscribe(subscriber)
    EventBus.publish(EVENT, organization_id: 1)

    assert_equal 0, calls
  end

  private
    def subscribe(&handler)
      @subscribers << EventBus.subscribe(EVENT, &handler)
    end
end
