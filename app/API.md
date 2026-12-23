# Referensi API CV SBT (Dart backend — port 8081)

Base URL: `http://localhost:8081` (override via `--dart-define=API_BASE=...`).

Semua request/response JSON. Error: HTTP >=400 dengan body `{"error": "<pesan Indonesia>"}`.
Sukses: body JSON berisi kunci sesuai endpoint di bawah. Kirim header
`Authorization: Bearer <token>` untuk endpoint auth.

## Auth
| Method | Path | Body | Respons |
|---|---|---|---|
| POST | `/api/auth/login` | `{email, password}` | `{token, user}` |
| POST | `/api/auth/register` | `{full_name, email, password, user_type: 'individual'\|'corporate', phone?, address?, city?, postal_code?, company_name?, company_address?, pic_name?, pic_phone?, pic_email?, tax_id?}` | `{token, user}` (201) |
| POST | `/api/auth/forgot-password` | `{email}` | `{token, message}` |
| POST | `/api/auth/reset-password` | `{token, password, password_confirm}` | `{message}` |
| GET | `/api/auth/me` | – | `{user, profile}` |

`user` = `{id, full_name, email, phone_number, user_type, status, created_at}`
`profile` = baris `individual_customers` (address, city, postal_code…) atau
`corporate_customers` (company_name, company_address, pic_name, pic_phone, pic_email, tax_id, city, postal_code), bisa `null`.

## Katalog (publik)
| Method | Path | Query | Respons |
|---|---|---|---|
| GET | `/api/products` | `search`, `category` | `{products, categories, search, category}` |
| GET | `/api/products/<id>` | – | `{product}` |
| GET | `/api/categories` | – | `{categories}` |

`product` = `{id, product_code, product_name, description, category, unit_price, stock_quantity, min_order_quantity, image_url, is_active, created_at, updated_at}`
`image_url` relatif, contoh `/assets/xxx.jpeg` → gabung dengan base URL.
**Spasi di URL gambar harus di-encode** (`Uri.encodeComponent`).

## Pesanan (individual & corporate — GET saja kecuali disebut)
| Method | Path | Body | Respons |
|---|---|---|---|
| GET | `/api/orders` | – | `{orders}` (hanya milik login) |
| POST | `/api/orders` | `{shipping_address, notes?, items:[{product_id, quantity}]}` | `{message, order_id, order_number}` (201, **individual only**) |
| GET | `/api/orders/<id>` | – | `{order, items, logs, payment}` |
| POST | `/api/orders/<id>/payment` | `{amount_paid, payment_method:'bank_transfer', file_name, file_base64}` (base64 murni atau data-URL) | `{message, payment_proof_url}` |
| POST | `/api/orders/<id>/cancel` | – | `{message}` (hanya status pending) |
| GET | `/api/orders/<id>/invoice` | – | `{order, items, payment, customer}` (hanya completed) |
| POST | `/api/orders/<id>/repeat` | – | `{message, items:[{product_id, quantity, product_name}]}` → client taruh ke keranjang |

`order` = `{id, order_number, customer_id, customer_type, total_amount, status, shipping_address, notes, due_date, deleted_at, created_at, updated_at}`
`items[]` = `{id, order_id, product_id, quantity, unit_price, subtotal, product_name, product_code, image_url}`
`logs[]` = `{id, order_id, old_status, new_status, changed_by, notes, created_at}`
`payment` = `{id, order_id, payment_method, amount_paid, payment_proof_url, status, verified_by, verified_at, created_at, updated_at}` atau `null`

Status order: `pending, verified, processing, ready_to_ship, shipped, completed, cancelled`.

## Purchase Order (corporate only)
| Method | Path | Body | Respons |
|---|---|---|---|
| GET | `/api/po` | – | `{pos:[{order, po}]}` |
| POST | `/api/po` | `{shipping_address, notes?, items:[{product_id, quantity}]}` | `{message, order_id, order_number, po_number}` (201) |
| GET | `/api/po/<id>` | – | `{order, po, items, logs, payment}` |
| POST | `/api/po/<id>` | (sama seperti store; hanya status pending) | `{message}` |
| POST | `/api/po/<id>/cancel` | – | `{message}` |
| POST | `/api/po/<id>/repeat` | – | `{message, order_id, order_number, po_number}` (201) |
| GET | `/api/po/<id>/print` | – | `{order, po, items, company, company_contact}` |

`po` = `{id, order_id, po_number, po_document_url, submitted_at, status, created_at, updated_at}` atau `null`.
PO **tidak memotong stok**. `company` = baris corporate_customers, `company_contact` = `{full_name, email, phone_number}`.

## Notifikasi (semua role login)
| Method | Path | Respons |
|---|---|---|
| GET | `/api/notifications` | `{notifications, unread_count}` |
| GET | `/api/notifications/unread-count` | `{count}` |
| POST | `/api/notifications/<id>/read` | `{message, link}` |
| POST | `/api/notifications/read-all` | `{message}` |

`notif` = `{id, order_id, notification_type, message, link, status, is_read, sent_at, created_at}`
`link` = path internal (mis. `/orders/12`) → pakai `context.go(link)` setelah dibaca.

## Profil (semua role login)
| Method | Path | Body | Respons |
|---|---|---|---|
| GET | `/api/profile` | – | `{user, profile}` |
| POST | `/api/profile` | `{full_name, email, phone_number, address?, city?, postal_code?, company_name?, company_address?, pic_name?, pic_phone?, pic_email?, tax_id?}` | `{message}` |
| POST | `/api/profile/change-password` | `{current_password, new_password, confirm_password}` | `{message}` |

## Dashboard pelanggan
| Method | Path | Respons |
|---|---|---|
| GET | `/api/dashboard` | individual: `{customer_name, customer_id, active_orders, recent_orders:[order+product_name+item_count], recommended_products:[product], latest_shipped_order}` ; corporate: `{customer_name, company_name, active_po_count, monthly_transaction_count, pending_payment_count, completed_count, recent_orders:[order], credit_limit, credit_used, credit_available, credit_percentage, running_bill, due_date, latest_shipped_order}` |
| GET | `/api/dashboard/credit-detail` | corporate: `{company_name, credit_limit, credit_used, credit_available, credit_percentage, running_bill, due_date, unpaid_orders:[order], paid_orders:[order]}` |

## ADMIN (`role: admin`)
| Method | Path | Body/Query | Respons |
|---|---|---|---|
| GET | `/api/admin/dashboard` | – | `{pending_orders, pending_payments, low_stock, total_orders, recent_orders:[order+full_name+user_type+product_name+item_count]}` |
| GET | `/api/admin/orders` | `status, customer_type, date_from, date_to` | `{orders:[order]}` |
| GET | `/api/admin/orders/export` | – | CSV (BOM UTF-8) — `content-disposition` filename |
| GET | `/api/admin/orders/<id>` | – | `{order, items, logs, payment, customer, company}` |
| POST | `/api/admin/orders/<id>/status` | `{status, notes?, due_date?}` | `{message}` /400 transisi invalid |
| POST | `/api/admin/orders/<id>/delete` | – | `{message}` (soft delete) |
| POST | `/api/admin/orders/<id>/restore` | – | `{message}` |
| POST | `/api/admin/orders/delete-all` | – | `{message}` |
| GET | `/api/admin/orders/<id>/print-po` | – | `{order, po, items, company, company_contact}` |
| GET | `/api/admin/payments` | – | `{payments:[payment+order_number+order_status+full_name+email]}` |
| POST | `/api/admin/payments/<id>/verify` | `{action:'verify'\|'reject'}` | `{message}` |
| GET | `/api/admin/products` | – | `{products:[product]}` |
| POST | `/api/admin/products` | `{product_code, product_name, description?, category?, unit_price, stock_quantity?, min_order_quantity?, image_url?, is_active?}` | `{message}` (201) /409 duplikat |
| POST | `/api/admin/products/<id>` | (sama) | `{message}` |
| POST | `/api/admin/products/<id>/delete` | – | `{message}` |
| GET | `/api/admin/customers` | `keyword, user_type` | `{customers:[user]}` |
| GET | `/api/admin/customers/<id>` | – | `{customer, profile}` |
| POST | `/api/admin/customers/<id>` | `{full_name, email, phone_number, address?…}` | `{message}` |
| POST | `/api/admin/customers/<id>/toggle-status` | – | `{message, status}` |
| POST | `/api/admin/customers/<id>/reset-password` | `{new_password, confirm_password}` (min6) | `{message}` |
| POST | `/api/admin/customers/<id>/delete` | – | `{message}` (nonaktifkan) |
| GET | `/api/admin/trash` | – | `{orders:[order+full_name]}` |
| POST | `/api/admin/trash/<id>/restore` | – | `{message}` |
| POST | `/api/admin/trash/restore-all` | – | `{message}` |
| POST | `/api/admin/trash/<id>/force-delete` | – | `{message}` |
| GET | `/api/admin/reports` | `search` | `{orders:[po+order_number+total_amount+order_status+full_name+company_name+pic_name], search}` |
| GET | `/api/admin/settings` | – | `{settings:{key:value}}` |
| POST | `/api/admin/settings` | `{key, value}` | `{success:true}` |
| POST | `/api/admin/settings/change-password` | `{current_password, new_password}` (min8) | `{success, message}` (HTTP200 selalu) |
| POST | `/api/admin/settings/close-session` | – | `{success:true}` (no-op) |

Transisi status admin (400 jika melanggar):
`pending→[verified,cancelled]`, `verified→[processing,cancelled]`,
`processing→[ready_to_ship,cancelled]`, `ready_to_ship→[shipped,cancelled]`,
`shipped→[completed]`. `verified` utk corporate wajib `due_date`.

Label status (Bahasa): pending=Menunggu Verifikasi, verified=Terverifikasi,
processing=Diproses, ready_to_ship=Siap Dikirim, shipped=Dikirim,
completed=Selesai, cancelled=Dibatalkan.
