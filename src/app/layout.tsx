import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Álbum de Figurinhas Virtual",
  description: "Gerencie sua coleção de figurinhas e encontre parceiros de troca!",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="pt-BR">
      <body>{children}</body>
    </html>
  );
}
