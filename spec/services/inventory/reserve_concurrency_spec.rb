require "rails_helper"

RSpec.describe Inventory::Reserve, "concurrency" do
  # Transactional fixtures keep setup data inside the main thread's transaction,
  # where worker-thread database connections cannot see it.
  self.use_transactional_tests = false

  before do
    @shop = create(:shop)
    @product = create(:product, shop: @shop)
    @variant = create(:variant, product: @product)
    @location = create(:location)
    @inventory_item = create(
      :inventory_item,
      variant: @variant,
      location: @location,
      available_quantity: 5
    )
  end

  after do
    ReservationAuditLog.where(
      reservation_id: Reservation.where(shop_id: @shop.id).select(:id)
    ).delete_all
    Reservation.where(shop_id: @shop.id).delete_all
    InventoryItem.where(id: @inventory_item.id).delete_all
    Location.where(id: @location.id).delete_all
    Variant.where(id: @variant.id).delete_all
    Product.where(id: @product.id).delete_all
    Shop.where(id: @shop.id).delete_all
  end

  it "prevents concurrent reservation attempts from overselling inventory" do
    ready = Queue.new
    start = Queue.new
    results = Queue.new

    # Release the setup connection before workers check out their own connections.
    # Rails threads must use the connection pool because Active Record connections
    # are not safe to share across threads.
    ActiveRecord::Base.connection_pool.release_connection

    threads = 10.times.map do |attempt|
      Thread.new do
        ready << true
        start.pop

        ActiveRecord::Base.connection_pool.with_connection do
          results << described_class.call(
            shop_id: @shop.id,
            variant_id: @variant.id,
            location_id: @location.id,
            quantity: 1,
            idempotency_key: "concurrent-reservation-#{attempt}"
          )
        end
      rescue StandardError => error
        results << error
      end
    end

    10.times { ready.pop }
    10.times { start << true }
    threads.each(&:join)

    outcomes = 10.times.map { results.pop }
    thread_errors = outcomes.grep(StandardError)
    reservation_results = outcomes.reject { |outcome| outcome.is_a?(StandardError) }
    successes = reservation_results.select(&:success?)
    failures = reservation_results.reject(&:success?)

    expect(thread_errors).to be_empty
    expect(successes.count).to eq(5)
    expect(failures.count).to eq(5)
    expect(failures.map(&:error)).to all(eq(Inventory::Errors::INSUFFICIENT_INVENTORY))

    # The PostgreSQL row lock serializes the read-check-update sequence. Without
    # it, multiple workers could observe the same remaining quantity and oversell.
    @inventory_item.reload
    expect(@inventory_item.reserved_quantity).to eq(5)
    expect(@inventory_item.remaining_quantity).to eq(0)
    expect(@inventory_item.remaining_quantity).to be >= 0
    expect(Reservation.where(shop: @shop, status: "reserved").count).to eq(5)
  end
end
