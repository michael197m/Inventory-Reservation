class ReservationAuditLog < ApplicationRecord
  RESERVATION_CREATED = "reservation_created"
  RESERVATION_COMMITTED = "reservation_committed"
  RESERVATION_CANCELLED = "reservation_cancelled"
  RESERVATION_EXPIRED = "reservation_expired"

  belongs_to :reservation

  validates :event, presence: true
  validates :new_status, presence: true
end
