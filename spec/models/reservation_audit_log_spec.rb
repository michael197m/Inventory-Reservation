require "rails_helper"

RSpec.describe ReservationAuditLog, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:reservation) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:event) }
    it { is_expected.to validate_presence_of(:new_status) }
  end
end
