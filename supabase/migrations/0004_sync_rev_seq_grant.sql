-- Found by the live sync test: the rev column default calls nextval() as the signed-in user,
-- so authenticated needs USAGE on the sequence or every client write fails.
grant usage, select on sequence public.sync_rev_seq to authenticated;
