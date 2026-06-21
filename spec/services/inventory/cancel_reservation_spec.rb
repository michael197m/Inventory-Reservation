require "rails_helper"

RSpec.describe Inventory::CancelReservation do
  subject(:result) { described_class.call(reservation_id: reservation.id) }

  let(:inventory_item) do
    create(
      :inventory_item,
      available_quantity: 10,
      reserved_quantity: 4,
      committed_quantity: 2
    )
  end
  let(:reservation) do
    create(
      :reservation,
      shop: inventory_item.variant.product.shop,
      variant: inventory_item.variant,
      location: inventory_item.location,
      quantity: 3,
      status: "reserved"
    )
  end

  describe ".call" do
    it "successfully cancels a reserved reservation" do
      expect(result).to be_success
      expect(result.data).to eq(reservation)
      expect(result.error).to be_nil
    end

    it "decreases reserved quantity" do
      expect { result }
        .to change { inventory_item.reload.reserved_quantity }
        .from(4).to(1)
    end

    it "does not change committed quantity" do
      expect { result }.not_to change { inventory_item.reload.committed_quantity }
    end

    it "updates the reservation status to cancelled" do
      expect { result }
        .to change { reservation.reload.status }
        .from("reserved").to("cancelled")
    end

    it "creates a reservation_cancelled audit log" do
      expect { result }
        .to change {
          reservation.audit_logs.where(
            event: ReservationAuditLog::RESERVATION_CANCELLED
          ).count
        }.by(1)

      audit_log = reservation.audit_logs.first
      expect(audit_log.previous_status).to eq(Reservation::RESERVED)
      expect(audit_log.new_status).to eq(Reservation::CANCELLED)
    end

    it "is idempotent when cancelling the same reservation twice" do
      first_result = result
      second_result = described_class.call(reservation_id: reservation.id)

      expect(first_result).to be_success
      expect(second_result).to be_success
      expect(second_result.data).to eq(reservation.reload)
    end

    it "does not decrement reserved quantity twice" do
      result

      expect do
        described_class.call(reservation_id: reservation.id)
      end.not_to change { inventory_item.reload.reserved_quantity }
    end

    it "does not create another audit log when cancelled twice" do
      result

      expect do
        described_class.call(reservation_id: reservation.id)
      end.not_to change {
        reservation.audit_logs.where(
          event: ReservationAuditLog::RESERVATION_CANCELLED
        ).count
      }
    end

    it "returns reservation_not_found for a missing reservation" do
      result = described_class.call(reservation_id: 0)

      expect(result).not_to be_success
      expect(result.data).to be_nil
      expect(result.error).to eq(Inventory::Errors::RESERVATION_NOT_FOUND)
    end

    it "returns reservation_not_cancellable for a committed reservation" do
      reservation.update!(status: "committed")

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::RESERVATION_NOT_CANCELLABLE)
    end

    it "returns an expired reservation without changing inventory" do
      reservation.update!(status: "expired")

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
      expect(result).to be_success
      expect(result.data).to eq(reservation)
    end

    it "returns inventory_state_invalid when reserved quantity is too low" do
      inventory_item.update!(reserved_quantity: 2)

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::INVENTORY_STATE_INVALID)
      expect(reservation.reload.status).to eq("reserved")
      expect(inventory_item.reload.reserved_quantity).to eq(2)
      expect(inventory_item.committed_quantity).to eq(2)
    end
  end
end
