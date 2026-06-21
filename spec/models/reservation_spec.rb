require "rails_helper"

RSpec.describe Reservation, type: :model do
  subject(:reservation) { build(:reservation) }

  describe "associations" do
    it { is_expected.to belong_to(:shop) }
    it { is_expected.to belong_to(:variant) }
    it { is_expected.to belong_to(:location) }
    it { is_expected.to have_many(:audit_logs).class_name("ReservationAuditLog").dependent(:destroy) }
  end

  describe "validations" do
    it { is_expected.to validate_numericality_of(:quantity).only_integer.is_greater_than(0) }
    it { is_expected.to validate_inclusion_of(:status).in_array(described_class::STATUSES) }
    it { is_expected.to validate_presence_of(:idempotency_key) }
    it { is_expected.to validate_uniqueness_of(:idempotency_key).scoped_to(:shop_id) }

    it "requires expires_at when reserved" do
      reservation.status = "reserved"
      reservation.expires_at = nil

      expect(reservation).not_to be_valid
      expect(reservation.errors[:expires_at]).to include("can't be blank")
    end

    it "does not require expires_at for other statuses" do
      reservation.status = "committed"
      reservation.expires_at = nil

      expect(reservation).to be_valid
    end
  end

  describe "scopes" do
    let!(:reserved_reservation) { create(:reservation, status: described_class::RESERVED) }
    let!(:committed_reservation) { create(:reservation, status: described_class::COMMITTED) }
    let!(:cancelled_reservation) { create(:reservation, status: described_class::CANCELLED) }
    let!(:expired_reservation) { create(:reservation, status: described_class::EXPIRED) }

    it "filters reservations by status" do
      expect(described_class.reserved).to contain_exactly(reserved_reservation)
      expect(described_class.committed).to contain_exactly(committed_reservation)
      expect(described_class.cancelled).to contain_exactly(cancelled_reservation)
      expect(described_class.expired).to contain_exactly(expired_reservation)
    end

    it "finds reserved reservations whose expiration time has passed" do
      due_reservation = create(
        :reservation,
        status: described_class::RESERVED,
        expires_at: 1.minute.ago
      )
      create(
        :reservation,
        status: described_class::RESERVED,
        expires_at: 1.minute.from_now
      )

      expect(described_class.expired_before(Time.current)).to contain_exactly(due_reservation)
    end
  end

  describe "status predicates" do
    {
      reserved?: described_class::RESERVED,
      committed?: described_class::COMMITTED,
      cancelled?: described_class::CANCELLED,
      expired?: described_class::EXPIRED
    }.each do |predicate, status|
      it "reports #{status} status" do
        reservation.status = status

        expect(reservation.public_send(predicate)).to be(true)
      end
    end
  end

  describe "status transitions" do
    it "marks a reservation as committed" do
      reservation = create(:reservation)

      reservation.mark_committed!

      expect(reservation.reload).to be_committed
    end

    it "marks a reservation as cancelled" do
      reservation = create(:reservation)

      reservation.mark_cancelled!

      expect(reservation.reload).to be_cancelled
    end

    it "marks a reservation as expired" do
      reservation = create(:reservation)

      reservation.mark_expired!

      expect(reservation.reload).to be_expired
    end
  end
end
