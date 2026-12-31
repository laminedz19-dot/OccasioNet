-- In-app notifications for messages and listing moderation.
-- Staged for review only; this migration is not applied to hosted Supabase.
create table if not exists public.user_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  type text not null check (
    type in ('new_message', 'listing_published', 'listing_rejected', 'listing_hidden', 'listing_sold', 'listing_paused', 'payment_approved', 'payment_rejected')
  ),
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) <= 500),
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists user_notifications_inbox_idx
  on public.user_notifications (user_id, created_at desc);
create index if not exists user_notifications_unread_idx
  on public.user_notifications (user_id, created_at desc)
  where read_at is null;

alter table public.user_notifications enable row level security;
revoke all on public.user_notifications from anon, authenticated;
grant select on public.user_notifications to authenticated;
grant update (read_at) on public.user_notifications to authenticated;

drop policy if exists user_notifications_select_own on public.user_notifications;
create policy user_notifications_select_own
  on public.user_notifications for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists user_notifications_mark_own_read on public.user_notifications;
create policy user_notifications_mark_own_read
  on public.user_notifications for update to authenticated
  using (user_id = (select auth.uid()) and read_at is null)
  with check (user_id = (select auth.uid()) and read_at is not null);

create or replace function private.notify_listing_message_recipient()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient uuid;
  v_listing_id uuid;
  v_listing_title text;
begin
  select
    case when c.buyer_id = new.sender_id then c.seller_id else c.buyer_id end,
    c.listing_id,
    l.title
  into v_recipient, v_listing_id, v_listing_title
  from public.listing_conversations c
  join public.listings l on l.id = c.listing_id
  where c.id = new.conversation_id
    and new.sender_id in (c.buyer_id, c.seller_id);

  if v_recipient is not null then
    insert into public.user_notifications (user_id, type, title, body, data)
    values (
      v_recipient,
      'new_message',
      'رسالة جديدة',
      coalesce(v_listing_title, 'إعلان'),
      jsonb_build_object(
        'conversation_id', new.conversation_id,
        'listing_id', v_listing_id,
        'listing_title', coalesce(v_listing_title, 'إعلان')
      )
    );
  end if;
  return new;
end;
$$;

revoke all on function private.notify_listing_message_recipient() from public;

drop trigger if exists listing_message_notification_trigger on public.listing_messages;
create trigger listing_message_notification_trigger
  after insert on public.listing_messages
  for each row execute function private.notify_listing_message_recipient();

create or replace function private.notify_listing_status_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_type text;
  v_title text;
  v_body text;
begin
  if new.status is not distinct from old.status then
    return new;
  end if;

  v_type := case new.status
    when 'published' then 'listing_published'
    when 'rejected' then 'listing_rejected'
    when 'hidden_by_admin' then 'listing_hidden'
    when 'sold' then 'listing_sold'
    when 'paused' then 'listing_paused'
    else null
  end;

  if v_type is null then
    return new;
  end if;

  v_title := case new.status
    when 'published' then 'تم نشر إعلانك'
    when 'rejected' then 'يحتاج إعلانك إلى تعديل'
    when 'hidden_by_admin' then 'تم إخفاء إعلانك'
    when 'sold' then 'تم تحديث حالة إعلانك'
    when 'paused' then 'تم إيقاف إعلانك مؤقتاً'
    else 'تحديث الإعلان'
  end;

  v_body := coalesce(new.title, 'إعلانك');

  insert into public.user_notifications (user_id, type, title, body, data)
  values (
    new.seller_id,
    v_type,
    v_title,
    v_body,
    jsonb_build_object('listing_id', new.id, 'listing_title', v_body, 'status', new.status)
  );

  return new;
end;
$$;

revoke all on function private.notify_listing_status_change() from public;

drop trigger if exists listing_status_notification_trigger on public.listings;
create trigger listing_status_notification_trigger
  after update of status on public.listings
  for each row execute function private.notify_listing_status_change();


create or replace function private.notify_payment_request_status_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_type text;
  v_title text;
  v_body text;
begin
  if new.status is not distinct from old.status then
    return new;
  end if;

  v_type := case new.status
    when 'approved' then 'payment_approved'
    when 'rejected' then 'payment_rejected'
    else null
  end;
  if v_type is null then
    return new;
  end if;

  v_title := case new.status
    when 'approved' then 'تم قبول طلب الدفع'
    when 'rejected' then 'تم رفض طلب الدفع'
    else 'تحديث طلب الدفع'
  end;
  v_body := left(
    case new.status
      when 'approved' then 'تمت الموافقة على طلبك بقيمة ' || new.amount_dzd::text || ' دج.'
      when 'rejected' then coalesce(nullif(new.rejection_reason, ''), 'يرجى مراجعة إثبات الدفع.')
      else 'تم تحديث حالة طلب الدفع.'
    end,
    500
  );

  insert into public.user_notifications (user_id, type, title, body, data)
  values (
    new.user_id,
    v_type,
    v_title,
    v_body,
    jsonb_build_object('payment_request_id', new.id, 'status', new.status)
  );

  return new;
end;
$fn$;

revoke all on function private.notify_payment_request_status_change() from public;

drop trigger if exists payment_request_notification_trigger on public.payment_requests;
create trigger payment_request_notification_trigger
  after update of status on public.payment_requests
  for each row execute function private.notify_payment_request_status_change();

do $mig$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'user_notifications'
     ) then
    execute 'alter publication supabase_realtime add table public.user_notifications';
  end if;
end
$mig$;
