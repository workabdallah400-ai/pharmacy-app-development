'use client'

import { useMemo, useState } from 'react'
import {
  AlertTriangle,
  Barcode,
  Bell,
  ChevronDown,
  CircleHelp,
  ClipboardList,
  LayoutDashboard,
  Menu,
  Minus,
  PackageSearch,
  Plus,
  Printer,
  ReceiptText,
  Search,
  Settings,
  ShoppingCart,
  SlidersHorizontal,
  Trash2,
  UserRound,
  WalletCards,
  X,
} from 'lucide-react'

type Product = {
  id: number
  name: string
  generic: string
  category: string
  price: number
  stock: number
  expiry: string
  color: string
}

type CartItem = Product & { quantity: number }

const products: Product[] = [
  { id: 1, name: 'بانادول إكسترا', generic: 'باراسيتامول ٥٠٠ مجم', category: 'مسكنات', price: 68.5, stock: 24, expiry: '٠٣ / ٢٠٢٧', color: 'mint' },
  { id: 2, name: 'كونجستال', generic: 'باراسيتامول + مضاد احتقان', category: 'البرد والإنفلونزا', price: 42, stock: 8, expiry: '١١ / ٢٠٢٦', color: 'blue' },
  { id: 3, name: 'أوجمنتين ٦٢٥', generic: 'أموكسيسيلين / كلافولانيك', category: 'مضادات حيوية', price: 126, stock: 5, expiry: '٠٩ / ٢٠٢٦', color: 'amber' },
  { id: 4, name: 'فولتارين إيمولجيل', generic: 'ديكلوفيناك ١٪', category: 'مسكنات', price: 89, stock: 31, expiry: '٠١ / ٢٠٢٨', color: 'purple' },
  { id: 5, name: 'فيتامين د٣', generic: 'كوليكالسيفيرول ١٠٠٠ وحدة', category: 'فيتامينات', price: 115, stock: 16, expiry: '٠٨ / ٢٠٢٧', color: 'orange' },
  { id: 6, name: 'أوميبرازول', generic: 'أوميبرازول ٢٠ مجم', category: 'الجهاز الهضمي', price: 54, stock: 42, expiry: '٠٥ / ٢٠٢٨', color: 'teal' },
]

const categories = ['الكل', 'مسكنات', 'البرد والإنفلونزا', 'مضادات حيوية', 'فيتامينات', 'الجهاز الهضمي']
const formatEgp = (amount: number) => `${amount.toLocaleString('ar-EG', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} ج.م`

export default function Page() {
  const [query, setQuery] = useState('')
  const [activeCategory, setActiveCategory] = useState('الكل')
  const [cart, setCart] = useState<CartItem[]>([products[0], products[2]].map((product, index) => ({ ...product, quantity: index ? 1 : 2 })))
  const [discount, setDiscount] = useState(0)
  const [notice, setNotice] = useState('')

  const filteredProducts = useMemo(() => products.filter((product) => {
    const matchesQuery = `${product.name} ${product.generic}`.includes(query)
    const matchesCategory = activeCategory === 'الكل' || product.category === activeCategory
    return matchesQuery && matchesCategory
  }), [query, activeCategory])

  const subtotal = cart.reduce((sum, item) => sum + item.price * item.quantity, 0)
  const total = Math.max(0, subtotal - discount)

  function addToCart(product: Product) {
    if (product.stock < 1) {
      setNotice('لا توجد كمية متاحة من هذا الصنف')
      return
    }
    setCart((current) => current.some((item) => item.id === product.id)
      ? current.map((item) => item.id === product.id ? { ...item, quantity: Math.min(item.quantity + 1, product.stock) } : item)
      : [...current, { ...product, quantity: 1 }])
    setNotice(`${product.name} أضيف إلى الفاتورة`)
  }

  function updateQuantity(id: number, delta: number) {
    setCart((current) => current.flatMap((item) => {
      if (item.id !== id) return [item]
      const quantity = Math.min(item.stock, item.quantity + delta)
      return quantity > 0 ? [{ ...item, quantity }] : []
    }))
  }

  return (
    <main className="pharmacy-shell" dir="rtl">
      <aside className="sidebar">
        <div className="brand"><div className="brand-mark">+</div><div><strong>صيدلية نُور</strong><span>نظام الإدارة الذكي</span></div></div>
        <div className="branch-card"><span className="status-dot" /> الفرع الرئيسي <ChevronDown size={15} /></div>
        <nav className="nav-list" aria-label="القائمة الرئيسية">
          <p className="nav-label">الرئيسية</p>
          <a href="#" className="nav-item"><LayoutDashboard size={19} /> لوحة التحكم</a>
          <a href="#" className="nav-item"><PackageSearch size={19} /> المخزون <b>٣</b></a>
          <a href="#" className="nav-item active"><ShoppingCart size={19} /> نقطة البيع <span className="nav-arrow">‹</span></a>
          <a href="#" className="nav-item"><ReceiptText size={19} /> المبيعات والفواتير</a>
          <p className="nav-label">الإدارة</p>
          <a href="#" className="nav-item"><ClipboardList size={19} /> التقارير</a>
          <a href="#" className="nav-item"><UserRound size={19} /> العملاء</a>
          <a href="#" className="nav-item"><Settings size={19} /> الإعدادات</a>
        </nav>
        <div className="sidebar-bottom"><div className="profile"><div className="avatar">أ</div><div><strong>أحمد محمد</strong><span>كاشير</span></div><ChevronDown size={16} /></div><div className="support"><CircleHelp size={18} /><span>هل تحتاج إلى مساعدة؟<strong>مركز الدعم</strong></span></div></div>
      </aside>

      <section className="workspace">
        <header className="topbar"><div className="mobile-menu"><Menu size={20} /></div><div><p className="eyebrow">الأربعاء، ١٥ يناير ٢٠٢٥</p><h1>نقطة البيع <span>•</span> <small>بيع سريع وآمن</small></h1></div><div className="top-actions"><button className="icon-button" aria-label="الإشعارات"><Bell size={20} /><i /></button><div className="top-user"><div className="avatar small">أ</div><div><strong>أحمد محمد</strong><span>الكاشير الحالي</span></div><ChevronDown size={16} /></div></div></header>

        <div className="pos-layout">
          <section className="catalog-panel">
            <div className="scan-box"><Barcode size={24} /><input autoFocus value={query} onChange={(event) => setQuery(event.target.value)} placeholder="امسح الباركود أو ابحث عن اسم الدواء..." /><kbd>Ctrl + K</kbd><button aria-label="البحث"><Search size={21} /></button></div>
            <div className="quick-row"><div><span className="live-dot" /> قارئ الباركود متصل</div><button className="outline-button"><SlidersHorizontal size={17} /> بحث متقدم</button><span className="result-count">{filteredProducts.length} أصناف متاحة</span></div>
            <div className="category-row">{categories.map((category) => <button key={category} className={activeCategory === category ? 'category active' : 'category'} onClick={() => setActiveCategory(category)}>{category}</button>)}</div>
            <div className="products-grid">{filteredProducts.map((product) => <button className="product-card" key={product.id} onClick={() => addToCart(product)}><div className={`product-art ${product.color}`}><span>{product.name.slice(0, 1)}</span><small>دواء</small></div><div className="product-info"><div><strong>{product.name}</strong><span>{product.generic}</span></div><div className="product-footer"><b>{formatEgp(product.price)}</b><span className={product.stock <= 8 ? 'stock low' : 'stock'}>{product.stock <= 8 ? 'مخزون منخفض' : `متوفر: ${product.stock}`}</span></div></div><div className="add-circle"><Plus size={16} /></div></button>)}</div>
            <div className="expiry-alert"><div className="alert-icon"><AlertTriangle size={20} /></div><div><strong>تنبيه مخزون</strong><p>هناك ٣ أصناف ستنتهي صلاحيتها خلال ٩٠ يومًا.</p></div><button>عرض التفاصيل <span>←</span></button></div>
          </section>

          <aside className="cart-panel"><div className="cart-heading"><div><div className="title-line"><h2>الفاتورة الحالية</h2><span className="invoice-badge">جديدة</span></div><span className="invoice-number">رقم الفاتورة #INV-20250115-008</span></div><button className="clear-button" onClick={() => setCart([])}><Trash2 size={16} /> تفريغ</button></div><div className="customer-select"><div className="customer-icon"><UserRound size={18} /></div><div><span>العميل</span><strong>عميل نقدي</strong></div><ChevronDown size={17} /></div><div className="cart-items">{cart.length === 0 ? <div className="empty-cart"><ShoppingCart size={34} /><p>الفاتورة فارغة</p><span>أضف دواءً من قائمة المنتجات</span></div> : cart.map((item) => <div className="cart-item" key={item.id}><div className={`mini-art ${item.color}`}>{item.name.slice(0, 1)}</div><div className="item-main"><strong>{item.name}</strong><span>{formatEgp(item.price)} للعبوة</span><div className="quantity"><button onClick={() => updateQuantity(item.id, -1)}><Minus size={13} /></button><b>{item.quantity}</b><button onClick={() => updateQuantity(item.id, 1)}><Plus size={13} /></button></div></div><div className="item-total">{formatEgp(item.price * item.quantity)}</div><button className="remove-item" onClick={() => setCart((current) => current.filter((cartItem) => cartItem.id !== item.id))}><X size={14} /></button></div>)}</div><div className="cart-summary"><div><span>المجموع الفرعي</span><b>{formatEgp(subtotal)}</b></div><div className="discount-line"><span>الخصم</span><button onClick={() => setDiscount(discount ? 0 : 10)}>{discount ? 'إزالة الخصم' : 'إضافة خصم'} <Plus size={13} /></button><b>- {formatEgp(discount)}</b></div><div className="total-line"><span>الإجمالي</span><strong>{formatEgp(total)}</strong></div><button className="pay-button" disabled={!cart.length} onClick={() => setNotice('تم تجهيز الفاتورة للدفع') }><WalletCards size={20} /> الدفع وتأكيد الفاتورة <span>←</span></button><div className="payment-hint"><Printer size={14} /> سيتم طباعة الفاتورة تلقائيًا بعد الدفع</div></div></aside>
        </div>
      </section>
      {notice && <button className="toast" onClick={() => setNotice('')}>{notice}<X size={16} /></button>}
    </main>
  )
}
