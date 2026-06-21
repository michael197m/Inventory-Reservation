FactoryBot.define do
  factory :reservation_audit_log do
    reservation
    event { ReservationAuditLog::RESERVATION_CREATED }
    previous_status { nil }
    new_status { Reservation::RESERVED }
    message { "Reservation created" }
    metadata { {} }
  end
end
