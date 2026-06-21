require "rails_helper"

RSpec.describe Inventory::Reserve do
  subject(:result) do
    described_class.call(
      shop_id:,
      variant_id: inventory_item.variant_id,
      location_id: inventory_item.location_id,
      quantity:,
      idempotency_key:
    )
  end

  let(:inventory_item) do
    create(
      :inventory_item,
      available_quantity: 10,
      reserved_quantity: 2,
      committed_quantity: 1
    )
  end
  let(:shop_id) { inventory_item.variant.product.shop_id }
  let(:quantity) { 3 }
  let(:idempotency_key) { "reserve-order-123" }

  describe ".call" do
    it "successfully creates a reservation" do
      expect { result }.to change(Reservation, :count).by(1)

      expect(result).to be_success
      expect(result.data).to be_persisted
      expect(result.error).to be_nil
    end

    it "increments reserved quantity" do
      expect { result }
        .to change { inventory_item.reload.reserved_quantity }
        .from(2).to(5)
    end

    it "returns insufficient_inventory when quantity is too high" do
      result = described_class.call(
        shop_id:,
        variant_id: inventory_item.variant_id,
        location_id: inventory_item.location_id,
        quantity: 8,
        idempotency_key:
      )

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::INSUFFICIENT_INVENTORY)
      expect(result.data).to be_nil
    end

    it "does not modify inventory when inventory is insufficient" do
      expect do
        described_class.call(
          shop_id:,
          variant_id: inventory_item.variant_id,
          location_id: inventory_item.location_id,
          quantity: 8,
          idempotency_key:
        )
      end.not_to change { inventory_item.reload.reserved_quantity }
    end

    it "returns an existing reservation for a duplicate idempotency key" do
      existing_reservation = create(
        :reservation,
        shop_id:,
        variant_id: inventory_item.variant_id,
        location_id: inventory_item.location_id,
        idempotency_key:
      )

      expect(result).to be_success
      expect(result.data).to eq(existing_reservation)
      expect(result.error).to be_nil
    end

    it "does not increment reserved quantity for a duplicate idempotency key" do
      create(
        :reservation,
        shop_id:,
        variant_id: inventory_item.variant_id,
        location_id: inventory_item.location_id,
        idempotency_key:
      )

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
    end

    it "returns the competing reservation when an idempotency race occurs" do
      existing_reservation = create(
        :reservation,
        shop_id:,
        variant_id: inventory_item.variant_id,
        location_id: inventory_item.location_id,
        idempotency_key:
      )
      allow(Reservation).to receive(:find_by).and_call_original
      allow(Reservation)
        .to receive(:find_by)
        .with(shop_id:, idempotency_key:)
        .and_return(nil)
      allow(Reservation).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique)

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
      expect(result).to be_success
      expect(result.data).to eq(existing_reservation)
    end

    it "returns inventory_not_found when no matching inventory item exists" do
      result = described_class.call(
        shop_id:,
        variant_id: create(:variant).id,
        location_id: create(:location).id,
        quantity:,
        idempotency_key:
      )

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::INVENTORY_NOT_FOUND)
      expect(result.data).to be_nil
    end

    it "rejects quantities less than or equal to zero" do
      [ 0, -1 ].each do |invalid_quantity|
        result = described_class.call(
          shop_id:,
          variant_id: inventory_item.variant_id,
          location_id: inventory_item.location_id,
          quantity: invalid_quantity,
          idempotency_key:
        )

        expect(result).not_to be_success
        expect(result.error).to eq(Inventory::Errors::INVALID_QUANTITY)
      end
    end

    it "rejects a missing idempotency key" do
      result = described_class.call(
        shop_id:,
        variant_id: inventory_item.variant_id,
        location_id: inventory_item.location_id,
        quantity:,
        idempotency_key: nil
      )

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::IDEMPOTENCY_KEY_REQUIRED)
      expect(result.data).to be_nil
    end

    it "creates the reservation with reserved status" do
      expect(result.data.status).to eq("reserved")
    end

    it "creates the reservation with an expiration time" do
      expect(result.data.expires_at).to be_present
      expect(result.data.expires_at).to be_within(1.second).of(15.minutes.from_now)
    end

    it "creates a reservation_created audit log" do
      expect { result }
        .to change {
          ReservationAuditLog.where(
            event: ReservationAuditLog::RESERVATION_CREATED
          ).count
        }.by(1)

      audit_log = result.data.audit_logs.first
      expect(audit_log.previous_status).to be_nil
      expect(audit_log.new_status).to eq(Reservation::RESERVED)
    end

    it "does not create another audit log for an idempotent duplicate" do
      first_result = result

      expect do
        described_class.call(
          shop_id:,
          variant_id: inventory_item.variant_id,
          location_id: inventory_item.location_id,
          quantity:,
          idempotency_key:
        )
      end.not_to change {
        first_result.data.audit_logs.where(
          event: ReservationAuditLog::RESERVATION_CREATED
        ).count
      }
    end
  end
end
