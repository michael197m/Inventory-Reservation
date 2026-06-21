module Inventory
  class CancelReservation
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
        when reservation.cancelled?
          success(reservation)
        when reservation.expired?
          # Expiration is responsible for releasing inventory, so cancellation
          # treats an expired reservation as complete without changing counters.
          success(reservation)
        when reservation.committed?
          failure(Errors::RESERVATION_NOT_CANCELLABLE)
        when reservation.reserved?
          cancel(reservation)
        else
          failure(Errors::RESERVATION_NOT_CANCELLABLE)
        end
      end
    end

    private

    attr_reader :reservation_id

    def cancel(reservation)
      inventory_item = InventoryItem.lock.find_by(
        variant_id: reservation.variant_id,
        location_id: reservation.location_id
      )

      return failure(Errors::INVENTORY_STATE_INVALID) unless inventory_item
      inventory_item.release_reserved!(reservation.quantity)
      reservation.mark_cancelled!
      reservation.audit_logs.create!(
        event: ReservationAuditLog::RESERVATION_CANCELLED,
        previous_status: Reservation::RESERVED,
        new_status: Reservation::CANCELLED,
        message: "Reservation cancelled",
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
