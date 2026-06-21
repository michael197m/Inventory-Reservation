module Inventory
  class CommitReservation
    def self.call(reservation_id:)
      new(reservation_id:).call
    end

    def initialize(reservation_id:)
      @reservation_id = reservation_id
    end

    def call
      Reservation.transaction do
        reservation = Reservation.lock.find_by(id: reservation_id)
        next failure(Errors::RESERVATION_NOT_FOUND) unless reservation

        case
        when reservation.committed?
          success(reservation)
        when reservation.cancelled?, reservation.expired?
          failure(Errors::RESERVATION_NOT_COMMITTABLE)
        when reservation.reserved?
          commit(reservation)
        else
          failure(Errors::RESERVATION_NOT_COMMITTABLE)
        end
      end
    end

    private

    attr_reader :reservation_id

    def commit(reservation)
      inventory_item = InventoryItem.lock.find_by(
        variant_id: reservation.variant_id,
        location_id: reservation.location_id
      )

      return failure(Errors::INVENTORY_STATE_INVALID) unless inventory_item
      inventory_item.commit_reserved!(reservation.quantity)
      reservation.mark_committed!
      reservation.audit_logs.create!(
        event: ReservationAuditLog::RESERVATION_COMMITTED,
        previous_status: Reservation::RESERVED,
        new_status: Reservation::COMMITTED,
        message: "Reservation committed",
        metadata: { quantity: reservation.quantity }
      )

      success(reservation)
    rescue ArgumentError
      failure(Errors::INVENTORY_STATE_INVALID)
    end

    def success(reservation)
      ApplicationServiceResult.success(data: reservation)
    end

    def failure(error)
      ApplicationServiceResult.failure(error:)
    end
  end
end
