-- Who the sale was credited to. Empty is an unattributed ("Guest") bill.
-- Purely a label on the sale; it changes no amount.
ALTER TABLE transactions
  ADD COLUMN IF NOT EXISTS salesperson TEXT NOT NULL DEFAULT '';
