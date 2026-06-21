require "rails_helper"

RSpec.describe ExpireReservationsJob, type: :job do
  describe "#perform" do
    let(:now) { Time.current }

    before do
      allow(Time).to receive(:current).and_return(now)
    end

    it "calls the expiration service" do
      result = ApplicationServiceResult.success(data: 0, metadata: { errors: [] })

      expect(Inventory::ExpireReservations)
        .to receive(:call)
        .with(now:)
        .and_return(result)

      described_class.perform_now
    end

    it "logs the expired count" do
      result = ApplicationServiceResult.success(data: 3, metadata: { errors: [] })
      allow(Inventory::ExpireReservations).to receive(:call).and_return(result)
      allow(Rails.logger).to receive(:info).and_call_original

      expect(Rails.logger).to receive(:info).with("Expired reservations: 3")

      described_class.perform_now
    end

    it "logs service errors without crashing" do
      errors = [
        {
          reservation_id: 123,
          error: Inventory::Errors::INVENTORY_STATE_INVALID
        }
      ]
      result = ApplicationServiceResult.failure(
        error: "expiration_failed",
        data: 1,
        metadata: { errors: }
      )
      allow(Inventory::ExpireReservations).to receive(:call).and_return(result)

      expect(Rails.logger)
        .to receive(:error)
        .with("Reservation expiration errors: #{errors.inspect}")

      expect { described_class.perform_now }.not_to raise_error
    end
  end
end
