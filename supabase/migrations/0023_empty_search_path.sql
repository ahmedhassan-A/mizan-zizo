-- Audit finding c (low): two security-definer functions used search_path=public. Both already schema-qualify
-- every object, so an empty search_path is safe. NOT applied to the live DB: needs owner approval.
-- Rollback: alter function public.is_admin() set search_path = public; alter function public.claim_gold_ohlc_day(date) set search_path = public;
alter function public.is_admin() set search_path = '';
alter function public.claim_gold_ohlc_day(date) set search_path = '';
