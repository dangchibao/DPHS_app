-- Hủy đơn may dùng chung phiếu nhận lại hàng (DT) và sự kiện CANCELLED với hủy hóa đơn.
DROP TRIGGER returns_quantity_guard;
-- @statement
CREATE TRIGGER returns_quantity_guard BEFORE INSERT ON return_lines WHEN NOT EXISTS(SELECT 1 FROM return_lines WHERE id=NEW.id) BEGIN
 SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM documents d JOIN invoice_lines l ON l.document_id=d.original_id AND l.store_id=d.store_id JOIN documents o ON o.id=l.document_id AND o.store_id=l.store_id WHERE d.id=NEW.document_id AND d.store_id=NEW.store_id AND d.type='DT' AND l.id=NEW.original_line_id AND o.type IN ('HD','DT','MR')) THEN RAISE(ABORT,'RETURN_REFERENCE_CONFLICT') END;
 SELECT CASE WHEN NEW.base_returned<>COALESCE((SELECT SUM(quantity) FROM return_lines WHERE store_id=NEW.store_id AND original_line_id=NEW.original_line_id),0) OR NEW.base_returned+NEW.quantity>(SELECT quantity FROM invoice_lines WHERE store_id=NEW.store_id AND id=NEW.original_line_id) THEN RAISE(ABORT,'RETURN_QUANTITY_CONFLICT') END;
END;
-- @statement
CREATE TRIGGER tailoring_cancel_guard BEFORE INSERT ON document_events WHEN NEW.type IN ('TAILOR_SEWING','TAILOR_READY','TAILOR_DELIVERED','CANCELLED') AND NOT EXISTS(SELECT 1 FROM document_events WHERE id=NEW.id) BEGIN
 SELECT CASE WHEN NEW.type<>'CANCELLED' AND EXISTS(SELECT 1 FROM document_events WHERE store_id=NEW.store_id AND document_id=NEW.document_id AND type='CANCELLED') THEN RAISE(ABORT,'TAILOR_CANCELLED') END;
 SELECT CASE WHEN NEW.type='CANCELLED' AND EXISTS(SELECT 1 FROM document_events WHERE store_id=NEW.store_id AND document_id=NEW.document_id AND type='TAILOR_DELIVERED') THEN RAISE(ABORT,'TAILOR_HANDED_OVER') END;
END;
-- @statement
INSERT INTO schema_metadata(version,applied_at) VALUES(31,datetime('now'));
