import React from 'react';
import Layout from '@theme/Layout';
import Front from '../front/Front';

export default function Home() {
  return (
    <Layout title="Your photos, sorted by what’s in them" description="Photeligence finds the albums in your photo library, on your own iPhone, iPad and Mac. These are its docs.">
      <Front />
    </Layout>
  );
}
