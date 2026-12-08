-- update.list reads the chapters uploaded in the last 3 months. With manga_id as the second column the index also answers
-- "which manga has one" without reading the chapter rows.
CREATE INDEX chapter_remote_date_upload_index ON chapter (remote_date_upload, manga_id);
