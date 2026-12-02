# frozen_string_literal: true

class DeletedEntity < ApplicationRecord
  validates :entity_name, inclusion: { in: %w[candidate] }
  validates :entity_id, :deleted_records, presence: true
  validate :deleted_records_map_tables_to_ids

  def self.delete(...) = raise_readonly
  def self.delete_all(...) = raise_readonly
  def self.update_all(...) = raise_readonly
  def self.raise_readonly = raise(ActiveRecord::ReadOnlyRecord, "#{name} is marked as readonly")

  def readonly? = persisted? || super
  def delete = self.class.raise_readonly

private

  def deleted_records_map_tables_to_ids
    return if deleted_records.blank?
    return if deleted_records.is_a?(Hash) && deleted_records.all? { |table, ids| table.present? && ids?(ids) }

    errors.add(:deleted_records, :invalid)
  end

  def ids?(ids)
    ids.is_a?(Array) && ids.any? && ids.all?(Integer)
  end
end
