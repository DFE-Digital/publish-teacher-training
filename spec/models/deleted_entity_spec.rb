# frozen_string_literal: true

require "rails_helper"

RSpec.describe DeletedEntity do
  describe "validations" do
    subject { build(:deleted_entity) }

    it { is_expected.to validate_inclusion_of(:entity_name).in_array(%w[candidate]) }
    it { is_expected.to validate_presence_of(:entity_id) }
    it { is_expected.to validate_presence_of(:deleted_records) }

    [
      ["an array", [123]],
      ["a table mapped to a single id", { "candidate" => 123 }],
      ["string ids", { "candidate" => %w[123] }],
      ["an empty id list", { "candidate" => [] }],
      ["a missing id", { "candidate" => [nil] }],
      ["a blank table name", { "" => [123] }],
    ].each do |description, deleted_records|
      it "rejects #{description}" do
        deleted_entity = build(:deleted_entity, deleted_records:)

        expect(deleted_entity).not_to be_valid
        expect(deleted_entity.errors[:deleted_records]).to eq(["must map each table name to a list of IDs"])
      end
    end
  end

  describe "append-only" do
    let!(:deleted_entity) { create(:deleted_entity) }

    it "cannot be updated" do
      expect { deleted_entity.update!(entity_id: 999) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "cannot be destroyed" do
      expect { deleted_entity.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "cannot be deleted" do
      expect { deleted_entity.delete }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "cannot be deleted by id" do
      expect { described_class.delete(deleted_entity.id) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "cannot be deleted in bulk" do
      expect { described_class.delete_all }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "cannot be updated in bulk" do
      expect { described_class.update_all(entity_id: 999) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end
  end
end
