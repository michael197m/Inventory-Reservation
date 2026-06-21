require "rails_helper"

RSpec.describe Inventory::ExpireReservations do
  subject(:result) { described_class.call(now:) }

  let(:now) { Time.current }

  def create_reservation(status: "reserved", expires_at: 1.minute.ago, quantity: 3, reserved_quantity: 4)
    inventory_item = create(
      :inventory_item,
      available_quantity: 10,
      reserved_quantity:,
      committed_quantity: 1
    )
    reservation = create(
      :reservation,
      shop: inventory_item.variant.product.shop,
      variant: inventory_item.variant,
      location: inventory_item.location,
      quantity:,
      status:,
      expires_at:
    )

    [ reservation, inventory_item ]
  end

  describe ".call" do
    it "expires a reserved reservation past its expiration time" do
      reservation, = create_reservation

      result

      expect(reservation.reload.status).to eq("expired")
    end

    it "does not expire a reservation with a future expiration time" do
      reservation, inventory_item = create_reservation(expires_at: 1.minute.from_now)

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
      expect(reservation.reload.status).to eq("reserved")
    end

    it "does not expire a committed reservation" do
      reservation, inventory_item = create_reservation(status: "committed")

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
      expect(reservation.reload.status).to eq("committed")
    end

    it "does not expire a cancelled reservation" do
      reservation, inventory_item = create_reservation(status: "cancelled")

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
      expect(reservation.reload.status).to eq("cancelled")
    end

    it "does not expire an already expired reservation" do
      reservation, inventory_item = create_reservation(status: "expired")

      expect { result }.not_to change { inventory_item.reload.reserved_quantity }
      expect(reservation.reload.status).to eq("expired")
    end

    it "decrements reserved quantity when expiring" do
      _, inventory_item = create_reservation

      expect { result }
        .to change { inventory_item.reload.reserved_quantity }
        .from(4).to(1)
    end

    it "updates the reservation status to expired" do
      reservation, = create_reservation

      expect { result }
        .to change { reservation.reload.status }
        .from("reserved").to("expired")
    end

    it "creates a reservation_expired audit log" do
      reservation, = create_reservation

      expect { result }
        .to change {
          reservation.audit_logs.where(
            event: ReservationAuditLog::RESERVATION_EXPIRED
          ).count
        }.by(1)

      audit_log = reservation.audit_logs.first
      expect(audit_log.previous_status).to eq(Reservation::RESERVED)
      expect(audit_log.new_status).to eq(Reservation::EXPIRED)
    end

    it "does not create another audit log when expiration runs again" do
      reservation, = create_reservation
      result

      expect do
        described_class.call(now:)
      end.not_to change {
        reservation.audit_logs.where(
          event: ReservationAuditLog::RESERVATION_EXPIRED
        ).count
      }
    end

    it "handles multiple expired reservations" do
      first_reservation, = create_reservation
      second_reservation, = create_reservation(quantity: 2)

      result

      expect(first_reservation.reload.status).to eq("expired")
      expect(second_reservation.reload.status).to eq("expired")
    end

    it "continues processing when one reservation has invalid inventory state" do
      invalid_reservation, = create_reservation(quantity: 3, reserved_quantity: 2)
      valid_reservation, valid_inventory_item = create_reservation

      expect { result }
        .to change { valid_inventory_item.reload.reserved_quantity }
        .from(4).to(1)
      expect(valid_reservation.reload.status).to eq("expired")
      expect(invalid_reservation.reload.status).to eq("reserved")
    end

    it "returns the number of expired reservations" do
      create_reservation
      create_reservation(quantity: 2)
      create_reservation(expires_at: 1.minute.from_now)

      expect(result.data).to eq(2)
      expect(result).to be_success
    end

    it "returns errors when some expirations fail" do
      invalid_reservation, = create_reservation(quantity: 3, reserved_quantity: 2)
      create_reservation

      expect(result).not_to be_success
      expect(result.data).to eq(1)
      expect(result.error).to eq("expiration_failed")
      expect(result.metadata[:errors]).to contain_exactly(
        reservation_id: invalid_reservation.id,
        error: Inventory::Errors::INVENTORY_STATE_INVALID
      )
    end
  end
end
