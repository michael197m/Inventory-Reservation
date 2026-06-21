require "rails_helper"

RSpec.describe Inventory::CommitReservation do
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
    it "successfully commits a reserved reservation" do
      expect(result).to be_success
      expect(result.data).to eq(reservation)
      expect(result.error).to be_nil
    end

    it "decreases reserved quantity" do
      expect { result }
        .to change { inventory_item.reload.reserved_quantity }
        .from(4).to(1)
    end

    it "increases committed quantity" do
      expect { result }
        .to change { inventory_item.reload.committed_quantity }
        .from(2).to(5)
    end

    it "updates the reservation status to committed" do
      expect { result }
        .to change { reservation.reload.status }
        .from("reserved").to("committed")
    end

    it "creates a reservation_committed audit log" do
      expect { result }
        .to change {
          reservation.audit_logs.where(
            event: ReservationAuditLog::RESERVATION_COMMITTED
          ).count
        }.by(1)

      audit_log = reservation.audit_logs.first
      expect(audit_log.previous_status).to eq(Reservation::RESERVED)
      expect(audit_log.new_status).to eq(Reservation::COMMITTED)
    end

    it "is idempotent when committing the same reservation twice" do
      first_result = result
      second_result = described_class.call(reservation_id: reservation.id)

      expect(first_result).to be_success
      expect(second_result).to be_success
      expect(second_result.data).to eq(reservation.reload)
    end

    it "does not increment committed quantity twice" do
      result

      expect do
        described_class.call(reservation_id: reservation.id)
      end.not_to change { inventory_item.reload.committed_quantity }
    end

    it "does not create another audit log when committed twice" do
      result

      expect do
        described_class.call(reservation_id: reservation.id)
      end.not_to change {
        reservation.audit_logs.where(
          event: ReservationAuditLog::RESERVATION_COMMITTED
        ).count
      }
    end

    it "returns reservation_not_found for a missing reservation" do
      result = described_class.call(reservation_id: 0)

      expect(result).not_to be_success
      expect(result.data).to be_nil
      expect(result.error).to eq(Inventory::Errors::RESERVATION_NOT_FOUND)
    end

    it "returns reservation_not_committable for a cancelled reservation" do
      reservation.update!(status: "cancelled")

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::RESERVATION_NOT_COMMITTABLE)
    end

    it "returns reservation_not_committable for an expired reservation" do
      reservation.update!(status: "expired")

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::RESERVATION_NOT_COMMITTABLE)
    end

    it "returns inventory_state_invalid when reserved quantity is too low" do
      inventory_item.update!(reserved_quantity: 2)

      expect(result).not_to be_success
      expect(result.error).to eq(Inventory::Errors::INVENTORY_STATE_INVALID)
      expect(reservation.reload.status).to eq("reserved")
      expect(inventory_item.reload.committed_quantity).to eq(2)
    end
  end
end
