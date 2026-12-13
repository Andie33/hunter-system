-- Merge a small area into a neighbour for ladders and area wars (players keep their own area).
-- Edit the two names, then run:  tools/sb.sh file admin/merge_area.sql
-- To undo: set merged_into_area_id = null for that area.
update public.areas set merged_into_area_id = (select id from public.areas where name = 'G-10')   -- into
 where name = 'G-11';                                                                             -- small area
select private.refresh_ladders();
