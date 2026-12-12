const {readFileSync} = require('node:fs');
const {resolve} = require('node:path');
const {before,after,beforeEach,test} = require('node:test');
const assert = require('node:assert/strict');
const {initializeTestEnvironment,assertSucceeds,assertFails} = require('@firebase/rules-unit-testing');
const {doc,getDoc,getDocs,collection,setDoc,updateDoc,runTransaction,writeBatch,serverTimestamp,Timestamp,setLogLevel} = require('firebase/firestore');
setLogLevel('silent');
let env;
const code = 'SunnyFlatInviteCode00000000000001';
const profile = (uid) => ({name:uid,email:`${uid}@example.com`,colorHex:'E07A5F',activeHouseholdId:null,createdAt:serverTimestamp()});
const dbAs = uid => env.authenticatedContext(uid,{email:`${uid}@example.com`}).firestore();
const inviteData = (hid,uid) => ({householdId:hid,createdBy:uid,expiresAt:Timestamp.fromMillis(Date.now()+86400000)});
async function createHome(db,uid,hid,token=code) {
  return runTransaction(db,async tx => {
    const account = (await tx.get(doc(db,`users/${uid}`))).data();
    tx.set(doc(db,`households/${hid}`),{name:'Flat',currencyCode:'TRY',currencySymbol:'₺',inviteCode:token,ownerId:uid,createdAt:serverTimestamp()});
    tx.set(doc(db,`households/${hid}/members/${uid}`),{name:account.name,colorHex:account.colorHex,isOwner:true,joinedAt:serverTimestamp()});
    tx.set(doc(db,`users/${uid}/households/${hid}`),{joinedAt:serverTimestamp()});
    tx.set(doc(db,`invites/${token}`),inviteData(hid,uid));
    tx.update(doc(db,`users/${uid}`),{activeHouseholdId:hid});
  });
}
async function join(db,uid,token=code) {
  return runTransaction(db,async tx => {
    const invitation = (await tx.get(doc(db,`invites/${token}`))).data();
    const hid = invitation.householdId;
    const index = await tx.get(doc(db,`users/${uid}/households/${hid}`));
    const account = (await tx.get(doc(db,`users/${uid}`))).data();
    if(!index.exists()) {
      tx.set(doc(db,`households/${hid}/members/${uid}`),{name:account.name,colorHex:account.colorHex,isOwner:false,joinedAt:serverTimestamp(),joinCode:token});
      tx.set(doc(db,`users/${uid}/households/${hid}`),{joinedAt:serverTimestamp()});
    }
    tx.update(doc(db,`users/${uid}`),{activeHouseholdId:hid});
  });
}
before(async()=> {
  env=await initializeTestEnvironment({projectId:'demo-homeloop',firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')}});
});
after(async()=>{if(env)await env.cleanup();});
beforeEach(async()=>{
  await env.clearFirestore();
  for(const uid of ['owner','mate','outsider'])await setDoc(doc(dbAs(uid),`users/${uid}`),profile(uid));
  await createHome(dbAs('owner'),'owner','home');
  await join(dbAs('mate'),'mate');
});
test('The supplied profile schema accepts server timestamps and rejects the previous householdIds shape',async()=>{
  const db=dbAs('new-user');
  await assertFails(setDoc(doc(db,'users/new-user'),{name:'New',email:'new-user@example.com',colorHex:'E07A5F',householdIds:[]}));
  await assertSucceeds(setDoc(doc(db,'users/new-user'),profile('new-user')));
});
test('Household creation atomically establishes metadata, owner membership, private index and invitation',async()=>{
  const db=dbAs('outsider');
  await assertSucceeds(createHome(db,'outsider','second','SecondInviteCode0000000000000001'));
  assert.equal((await getDoc(doc(db,'users/outsider'))).data().activeHouseholdId,'second');
  await assertSucceeds(getDoc(doc(db,'households/second')));
  await assertSucceeds(getDoc(doc(db,'users/outsider/households/second')));
});
test('Joining needs an invitation and does not read private household metadata before membership',async()=>{
  const db=dbAs('outsider');
  await assertFails(getDoc(doc(db,'households/home')));
  await assertSucceeds(getDoc(doc(db,`invites/${code}`)));
  await assertSucceeds(join(db,'outsider'));
  const first=(await getDoc(doc(db,'households/home/members/outsider'))).data().joinedAt;
  await assertSucceeds(join(db,'outsider'));
  assert.ok(first.isEqual((await getDoc(doc(db,'households/home/members/outsider'))).data().joinedAt));
});
test('Private indexes, profiles and household records cannot be listed or read by unrelated users',async()=>{
  const db=dbAs('outsider');
  await assertFails(getDoc(doc(db,'users/owner')));
  await assertFails(getDocs(collection(db,'users/owner/households')));
  await assertFails(getDocs(collection(db,'households')));
  await assertFails(getDocs(collection(db,'households/home/members')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'households/home')));
  await assertFails(getDocs(collection(dbAs('owner'),'households')));
  await assertSucceeds(getDocs(collection(dbAs('owner'),'users/owner/households')));
});
test('A forged membership, self-promotion or selecting an unjoined home is denied',async()=>{
  const db=dbAs('outsider');
  await assertFails(setDoc(doc(db,'households/home/members/outsider'),{name:'outsider',colorHex:'E07A5F',isOwner:false,joinedAt:serverTimestamp(),joinCode:code}));
  await assertFails(updateDoc(doc(db,'users/outsider'),{activeHouseholdId:'home'}));
  await assertFails(updateDoc(doc(dbAs('mate'),'households/home/members/mate'),{isOwner:true}));
});
test('Owner rename is allowed; a member cannot rename or remove another member',async()=>{
  await assertSucceeds(updateDoc(doc(dbAs('owner'),'households/home'),{name:'Renamed'}));
  await assertFails(updateDoc(doc(dbAs('mate'),'households/home'),{name:'Hijacked'}));
  const db=dbAs('mate'),batch=writeBatch(db);
  batch.delete(doc(db,'households/home/members/owner'));batch.delete(doc(db,'users/owner/households/home'));
  await assertFails(batch.commit());
});
test('Owner removal deletes only membership and index, without needing access to the private user profile',async()=>{
  const db=dbAs('owner');
  await assertFails(getDoc(doc(db,'users/mate')));
  const batch=writeBatch(db);
  batch.delete(doc(db,'households/home/members/mate'));batch.delete(doc(db,'users/mate/households/home'));
  await assertSucceeds(batch.commit());
  await assertFails(getDoc(doc(dbAs('mate'),'households/home')));
  await assertSucceeds(getDoc(doc(db,'households/home')));
});
test('Member departure clears active selection and retains household history',async()=>{
  await env.withSecurityRulesDisabled(async ctx=>setDoc(doc(ctx.firestore(),'households/home/expenses/past'),{amount:50}));
  const db=dbAs('mate'),batch=writeBatch(db);
  batch.delete(doc(db,'households/home/members/mate'));batch.delete(doc(db,'users/mate/households/home'));
  batch.update(doc(db,'users/mate'),{activeHouseholdId:null});
  await assertSucceeds(batch.commit());
  assert.equal((await getDoc(doc(db,'users/mate'))).data().activeHouseholdId,null);
  await assertSucceeds(getDoc(doc(dbAs('owner'),'households/home/expenses/past')));
});
test('Owner departure and ownership transfer remain forbidden by the supplied policy',async()=>{
  const db=dbAs('owner'),batch=writeBatch(db);
  batch.delete(doc(db,'households/home/members/owner'));batch.delete(doc(db,'users/owner/households/home'));
  batch.update(doc(db,'users/owner'),{activeHouseholdId:null});
  await assertFails(batch.commit());
  await assertFails(updateDoc(doc(db,'households/home'),{ownerId:'mate'}));
});
test('Invite rotation revokes the previous code, expired invitations fail and collisions do not overwrite a household',async()=>{
  const db=dbAs('owner'),fresh='RefreshedInviteCode00000000000001',batch=writeBatch(db);
  batch.set(doc(db,`invites/${fresh}`),inviteData('home','owner'));
  batch.update(doc(db,'households/home'),{inviteCode:fresh});batch.delete(doc(db,`invites/${code}`));
  await assertSucceeds(batch.commit());
  await assertFails(getDoc(doc(dbAs('outsider'),`invites/${code}`)));
  await assertSucceeds(join(dbAs('outsider'),'outsider',fresh));
  await assertFails(createHome(db,'owner','collision',fresh));
  await env.withSecurityRulesDisabled(async ctx=>updateDoc(doc(ctx.firestore(),`invites/${fresh}`),{expiresAt:Timestamp.fromMillis(0)}));
  await assertFails(getDoc(doc(dbAs('mate'),`invites/${fresh}`)));
});
