import type { Metadata, Viewport } from 'next';
import './globals.css';
import AdminProvider from '@/components/AdminProvider';
import Shell from '@/components/Shell';

export const metadata: Metadata = {
  title: 'Mploya Admin',
  description: 'Centro de control de Mploya',
  robots: { index: false, follow: false },
  icons: { icon: '/favicon.svg' },
};
export const viewport: Viewport = { themeColor: '#1F5ED9', width: 'device-width', initialScale: 1 };

const temaInicial = `try{var t=localStorage.getItem('mploya-admin-theme');if(!t)t=matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light';document.documentElement.dataset.theme=t}catch(e){}`;

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="es" suppressHydrationWarning>
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="" />
        {/* eslint-disable-next-line @next/next/no-page-custom-font */}
        <link href="https://fonts.googleapis.com/css2?family=DM+Sans:opsz,wght@9..40,400;9..40,500;9..40,600;9..40,700;9..40,800&display=swap" rel="stylesheet" />
        <script dangerouslySetInnerHTML={{ __html: temaInicial }} />
      </head>
      <body>
        <AdminProvider><Shell>{children}</Shell></AdminProvider>
      </body>
    </html>
  );
}
