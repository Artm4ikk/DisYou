alter table public.call_signals
  add column if not exists call_type text not null default 'audio';

alter table public.call_signals
  drop constraint if exists call_signals_call_type_check;

alter table public.call_signals
  add constraint call_signals_call_type_check
  check (call_type in ('audio', 'video'));
